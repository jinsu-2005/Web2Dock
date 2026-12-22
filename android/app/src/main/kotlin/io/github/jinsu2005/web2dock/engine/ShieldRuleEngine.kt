package io.github.jinsu2005.web2dock.engine

import io.github.jinsu2005.web2dock.security.UrlPolicy
import java.io.BufferedReader
import java.io.File
import java.io.InputStream
import java.io.InputStreamReader
import java.util.concurrent.atomic.AtomicReference

/**
 * Web2Dock Shield Engine v2.1 — Memory-safe, lock-free, zero-Regex ABP/uBO filter engine.
 *
 * Architecture:
 *  - ZERO `java.util.regex.Pattern` allocations! On Android ART, compiled regexes allocate
 *    ~25 KB each in native C++ ICU heap (`libicui18n`). Instead, wildcards (`*`) and ABP
 *    separators (`^`) are matched directly with a zero-allocation linear/DP CharSequence matcher.
 *  - Compact bitmask `RuleOptions` (singleton `EMPTY` + Int resource bitmasks + nullable domain
 *    arrays) eliminates per-rule `HashSet` heap pressure.
 *  - Immutable `CompiledRuleSet` swapped atomically via `AtomicReference` with bounded cosmetic
 *    budgets so memory stays < 25 MB even with all filter lists enabled.
 */
object ShieldRuleEngine {

    enum class ResourceType(val bit: Int) {
        DOCUMENT(1 shl 0),
        SCRIPT(1 shl 1),
        STYLESHEET(1 shl 2),
        IMAGE(1 shl 3),
        XHR(1 shl 4),
        SUBDOCUMENT(1 shl 5),
        MEDIA(1 shl 6),
        FONT(1 shl 7),
        PING(1 shl 8),
        POPUP(1 shl 9),
        OTHER(1 shl 10)
    }

    data class BlockDecision(
        val blocked: Boolean,
        val reason: String? = null,
        val rule: String? = null
    )

    internal class RuleOptions(
        /** -1 = any, 1 = third-party only ($3p), 0 = first-party only ($1p) */
        val thirdPartyMode: Byte = -1,
        val includeDomains: Array<String>? = null,
        val excludeDomains: Array<String>? = null,
        val includeTypesMask: Int = 0,
        val excludeTypesMask: Int = 0,
        val isImportant: Boolean = false,
        val isBadfilter: Boolean = false,
        val isUnsupported: Boolean = false
    ) {
        companion object {
            val EMPTY = RuleOptions()
            val UNSUPPORTED = RuleOptions(isUnsupported = true)
            val BADFILTER = RuleOptions(isBadfilter = true)
        }

        val hasAnyConstraint: Boolean
            get() = thirdPartyMode.toInt() != -1 ||
                includeDomains != null ||
                excludeDomains != null ||
                includeTypesMask != 0 ||
                excludeTypesMask != 0 ||
                isImportant

        fun matchesContext(pageHost: String?, isThirdParty: Boolean, type: ResourceType): Boolean {
            if (thirdPartyMode.toInt() == 1 && !isThirdParty) return false
            if (thirdPartyMode.toInt() == 0 && isThirdParty) return false
            if (includeTypesMask != 0 && (includeTypesMask and type.bit) == 0) return false
            if (excludeTypesMask != 0 && (excludeTypesMask and type.bit) != 0) return false

            val inc = includeDomains
            val exc = excludeDomains
            if (inc != null || exc != null) {
                val pHost = pageHost?.lowercase() ?: return false
                if (exc != null && matchesAnyDomainArray(pHost, exc)) return false
                if (inc != null && !matchesAnyDomainArray(pHost, inc)) return false
            }
            return true
        }
    }

    internal enum class MatchMode {
        HOST_ONLY,
        HOST_PREFIX,
        HOST_ABP_PATTERN,
        URL_PREFIX,
        URL_SUBSTRING,
        URL_ABP_PATTERN
    }

    internal class NetworkRule(
        val pattern: String,
        val matchMode: MatchMode,
        val isException: Boolean,
        val options: RuleOptions,
        val hostAnchor: String? = null
    ) {
        fun matchesUrl(host: String, hostAndPath: String, fullUrl: String): Boolean {
            return when (matchMode) {
                MatchMode.HOST_ONLY -> {
                    val anchor = hostAnchor ?: return false
                    host == anchor || host.endsWith(".$anchor")
                }
                MatchMode.HOST_PREFIX -> {
                    val anchor = hostAnchor ?: return false
                    if (host != anchor && !host.endsWith(".$anchor")) return false
                    val offset = host.length - anchor.length
                    hostAndPath.regionMatches(offset, pattern, 0, pattern.length, ignoreCase = false)
                }
                MatchMode.HOST_ABP_PATTERN -> {
                    val anchor = hostAnchor ?: return false
                    if (host != anchor && !host.endsWith(".$anchor")) return false
                    val offset = host.length - anchor.length
                    matchAbpPattern(pattern, hostAndPath, startIndex = offset, anchorStart = true)
                }
                MatchMode.URL_PREFIX -> fullUrl.startsWith(pattern)
                MatchMode.URL_SUBSTRING -> fullUrl.contains(pattern)
                MatchMode.URL_ABP_PATTERN -> matchAbpPattern(pattern, fullUrl, startIndex = 0, anchorStart = false)
            }
        }
    }

    internal class CompiledRuleSet(
        val fastBlockedDomains: Set<String> = emptySet(),
        val fastAllowedDomains: Set<String> = emptySet(),
        val hostBlockRules: Map<String, List<NetworkRule>> = emptyMap(),
        val hostAllowRules: Map<String, List<NetworkRule>> = emptyMap(),
        val generalBlockRules: List<NetworkRule> = emptyList(),
        val generalAllowRules: List<NetworkRule> = emptyList(),
        val globalCosmeticSelectors: List<String> = emptyList(),
        val domainCosmeticSelectors: Map<String, List<String>> = emptyMap(),
        val domainCosmeticExceptions: Map<String, Set<String>> = emptyMap(),
        val totalNetworkRules: Int = 0,
        val totalCosmeticRules: Int = 0
    )

    private const val MAX_GLOBAL_COSMETIC = 800
    private const val MAX_DOMAIN_COSMETIC_TOTAL = 12000
    private const val MAX_GENERAL_RULES = 8000

    private val currentRuleSet = AtomicReference(CompiledRuleSet())
    private val loadLock = Any()

    // ── Public API ────────────────────────────────────────────────────────────

    fun clearRules() {
        currentRuleSet.set(CompiledRuleSet())
    }

    fun getRuleCount(): Int = currentRuleSet.get().totalNetworkRules

    fun getCosmeticRuleCount(): Int = currentRuleSet.get().totalCosmeticRules

    /**
     * Serialized, memory-safe loading of filter list files.
     * Drops the previous snapshot reference only after compiling the compact new snapshot,
     * and prevents concurrent parses from doubling heap usage.
     */
    fun loadFromFiles(filePaths: List<String>): Int = synchronized(loadLock) {
        val builder = RuleSetBuilder()
        var loadedFiles = 0
        for (path in filePaths) {
            val file = File(path)
            if (!file.exists() || !file.isFile) continue
            try {
                file.inputStream().use { stream ->
                    parseStreamInto(stream, builder)
                }
                loadedFiles++
            } catch (_: Exception) {
                // Skip unreadable file without wiping the rest
            }
        }
        currentRuleSet.set(builder.build())
        loadedFiles
    }

    /**
     * Loads directly from raw lines (used by unit tests and in-memory sources).
     */
    fun loadFromLines(lines: Iterable<String>) = synchronized(loadLock) {
        val builder = RuleSetBuilder()
        for (line in lines) {
            parseLine(line.trim(), builder)
        }
        currentRuleSet.set(builder.build())
    }

    /**
     * Evaluates a single network request against the active immutable rule set.
     */
    fun evaluateRequest(
        url: String?,
        pageHost: String? = null,
        resourceType: ResourceType = ResourceType.OTHER,
        whitelistedHosts: Set<String> = emptySet()
    ): BlockDecision {
        if (url.isNullOrBlank()) return BlockDecision(false)
        val host = UrlPolicy.extractHost(url) ?: return BlockDecision(false)
        val normalizedPageHost = pageHost?.lowercase()

        if (whitelistedHosts.isNotEmpty()) {
            if (matchesAnyDomain(host, whitelistedHosts) ||
                (normalizedPageHost != null && matchesAnyDomain(normalizedPageHost, whitelistedHosts))
            ) {
                return BlockDecision(false)
            }
        }

        val ruleSet = currentRuleSet.get()
        if (ruleSet.totalNetworkRules == 0) return BlockDecision(false)

        val lowerUrl = url.lowercase()
        val schemePos = lowerUrl.indexOf("://")
        val hostAndPath = if (schemePos != -1) lowerUrl.substring(schemePos + 3) else lowerUrl
        val isThirdParty = if (normalizedPageHost.isNullOrBlank()) {
            false
        } else {
            !UrlPolicy.isSameSite(host, normalizedPageHost)
        }

        // 1. `$important` block rules override normal exceptions
        findHostMatch(
            host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty,
            resourceType, ruleSet.hostBlockRules, importantOnly = true
        )?.let { return BlockDecision(true, "Rule (important): ${it.pattern}", it.pattern) }

        // 2. Exception / allowlist rules
        if (matchesDomainSet(host, ruleSet.fastAllowedDomains) != null) {
            return BlockDecision(false)
        }
        if (findHostMatch(
                host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty,
                resourceType, ruleSet.hostAllowRules, importantOnly = false
            ) != null
        ) {
            return BlockDecision(false)
        }
        if (findGeneralMatch(
                host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty,
                resourceType, ruleSet.generalAllowRules
            ) != null
        ) {
            return BlockDecision(false)
        }

        // 3. Fast-path pure domain block (`||domain.com^` with no options)
        matchesDomainSet(host, ruleSet.fastBlockedDomains)?.let { matchedDomain ->
            return BlockDecision(true, "Domain: $matchedDomain", "||$matchedDomain^")
        }

        // 4. Host-indexed option / prefix / wildcard rules
        findHostMatch(
            host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty,
            resourceType, ruleSet.hostBlockRules, importantOnly = false
        )?.let { return BlockDecision(true, "Rule: ${it.pattern}", it.pattern) }

        // 5. General path / substring / wildcard rules
        findGeneralMatch(
            host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty,
            resourceType, ruleSet.generalBlockRules
        )?.let { return BlockDecision(true, "Pattern: ${it.pattern}", it.pattern) }

        return BlockDecision(false)
    }

    fun inferResourceType(
        url: String,
        isForMainFrame: Boolean,
        headers: Map<String, String>?
    ): ResourceType {
        if (isForMainFrame) return ResourceType.DOCUMENT

        val secFetchDest = headers?.entries
            ?.firstOrNull { it.key.equals("Sec-Fetch-Dest", ignoreCase = true) }
            ?.value?.lowercase()
        when (secFetchDest) {
            "document" -> return ResourceType.DOCUMENT
            "script", "worker", "sharedworker", "serviceworker" -> return ResourceType.SCRIPT
            "style" -> return ResourceType.STYLESHEET
            "image" -> return ResourceType.IMAGE
            "iframe", "frame", "object", "embed" -> return ResourceType.SUBDOCUMENT
            "audio", "video", "track" -> return ResourceType.MEDIA
            "font" -> return ResourceType.FONT
            "empty" -> return ResourceType.XHR
        }

        val accept = headers?.entries
            ?.firstOrNull { it.key.equals("Accept", ignoreCase = true) }
            ?.value?.lowercase() ?: ""
        if (accept.contains("text/css")) return ResourceType.STYLESHEET
        if (accept.startsWith("image/")) return ResourceType.IMAGE

        val pathPart = url.substringBefore('?').substringBefore('#').lowercase()
        val ext = pathPart.substringAfterLast('.', "")
        return when (ext) {
            "js", "mjs" -> ResourceType.SCRIPT
            "css" -> ResourceType.STYLESHEET
            "png", "jpg", "jpeg", "gif", "webp", "svg", "ico", "avif" -> ResourceType.IMAGE
            "woff", "woff2", "ttf", "otf", "eot" -> ResourceType.FONT
            "mp4", "webm", "m3u8", "ts", "mp3", "ogg", "m4a" -> ResourceType.MEDIA
            "json", "xml" -> ResourceType.XHR
            else -> ResourceType.OTHER
        }
    }

    fun getCosmeticCssForHost(
        pageHost: String?,
        whitelistedHosts: Set<String> = emptySet(),
        maxSelectors: Int = 200
    ): String? {
        if (pageHost.isNullOrBlank()) return null
        val host = pageHost.lowercase()
        if (whitelistedHosts.isNotEmpty() && matchesAnyDomain(host, whitelistedHosts)) {
            return null
        }

        val ruleSet = currentRuleSet.get()
        if (ruleSet.totalCosmeticRules == 0) return null

        val exceptions = HashSet<String>()
        collectDomainValues(host, ruleSet.domainCosmeticExceptions) { exceptions.addAll(it) }

        val selectors = LinkedHashSet<String>()
        collectDomainValues(host, ruleSet.domainCosmeticSelectors) { list ->
            for (sel in list) {
                if (!exceptions.contains(sel) && selectors.size < maxSelectors) {
                    selectors.add(sel)
                }
            }
        }
        for (sel in ruleSet.globalCosmeticSelectors) {
            if (selectors.size >= maxSelectors) break
            if (!exceptions.contains(sel)) {
                selectors.add(sel)
            }
        }

        if (selectors.isEmpty()) return null
        return selectors.joinToString(",") + "{display:none!important;visibility:hidden!important;}"
    }

    // ── Zero-Allocation ABP Glob/Separator Matcher ────────────────────────────

    /**
     * Matches an ABP filter [pattern] (already lowercased, supporting `*`, `^`, and trailing `|`)
     * against [target] (already lowercased) starting at [startIndex] with ZERO Regex or heap allocations.
     */
    internal fun matchAbpPattern(
        pattern: String,
        target: String,
        startIndex: Int,
        anchorStart: Boolean
    ): Boolean {
        val anchorEnd = pattern.endsWith('|') && pattern.length > 1
        val patLen = if (anchorEnd) pattern.length - 1 else pattern.length
        val tgtLen = target.length

        if (anchorStart) {
            return matchFrom(pattern, patLen, target, startIndex, tgtLen, anchorEnd)
        }

        // Unanchored: try matching starting at every valid position in target
        val firstChar = if (patLen > 0) pattern[0] else return true
        if (firstChar == '*') {
            return matchFrom(pattern, patLen, target, startIndex, tgtLen, anchorEnd)
        }
        for (pos in startIndex..tgtLen) {
            if (pos < tgtLen) {
                val c = target[pos]
                if (firstChar != '^' && c != firstChar) continue
                if (firstChar == '^' && !isAbpSeparator(c)) continue
            } else if (firstChar != '^') {
                break
            }
            if (matchFrom(pattern, patLen, target, pos, tgtLen, anchorEnd)) return true
        }
        return false
    }

    /**
     * Classic two-pointer wildcard matcher with ABP separator `^` support (O(N*M) worst case,
     * O(N) typical, zero allocations).
     */
    private fun matchFrom(
        pattern: String,
        patLen: Int,
        target: String,
        startPos: Int,
        tgtLen: Int,
        anchorEnd: Boolean
    ): Boolean {
        var pi = 0
        var ti = startPos
        var starPi = -1
        var starTi = -1

        while (pi < patLen) {
            val pc = pattern[pi]
            when {
                pc == '*' -> {
                    starPi = pi++
                    starTi = ti
                }
                pc == '^' -> {
                    if (ti < tgtLen && isAbpSeparator(target[ti])) {
                        pi++
                        ti++
                    } else if (ti == tgtLen) {
                        // ABP spec: `^` also matches end of URL
                        pi++
                    } else if (starPi != -1 && starTi < tgtLen) {
                        pi = starPi + 1
                        ti = ++starTi
                    } else {
                        return false
                    }
                }
                ti < tgtLen && target[ti] == pc -> {
                    pi++
                    ti++
                }
                starPi != -1 && starTi < tgtLen -> {
                    pi = starPi + 1
                    ti = ++starTi
                }
                else -> return false
            }
        }

        return !anchorEnd || ti == tgtLen
    }

    private fun isAbpSeparator(ch: Char): Boolean {
        return !((ch in 'a'..'z') ||
            (ch in '0'..'9') ||
            ch == '_' || ch == '.' || ch == '-' || ch == '%')
    }

    // ── Parsing ───────────────────────────────────────────────────────────────

    private fun parseStreamInto(stream: InputStream, builder: RuleSetBuilder) {
        BufferedReader(InputStreamReader(stream, Charsets.UTF_8), 16 * 1024).use { reader ->
            while (true) {
                val rawLine = reader.readLine() ?: break
                val line = rawLine.trim()
                if (line.isNotEmpty()) {
                    parseLine(line, builder)
                }
            }
        }
    }

    private fun parseLine(line: String, builder: RuleSetBuilder) {
        if (line.isEmpty() || line.startsWith('!') || line.startsWith('[')) {
            return
        }

        // Cosmetic / scriptlet / procedural rules (must run BEFORE skipping `#` comments,
        // because global hiding rules start with `##` or `#@#`)
        val cosmeticIdx = findCosmeticSeparator(line)
        if (cosmeticIdx != -1) {
            parseCosmeticRule(line, cosmeticIdx, builder)
            return
        }

        if (line.startsWith('#')) return

        // Hosts-file lines: `0.0.0.0 ad.example.com` or `127.0.0.1 ad.example.com`
        if (line.startsWith("0.0.0.0 ") || line.startsWith("127.0.0.1 ")) {
            val domain = line.substringAfter(' ').trim().substringBefore('#').trim().lowercase()
            if (isValidDomainToken(domain)) {
                builder.fastBlockedDomains.add(domain)
            }
            return
        }

        val isException = line.startsWith("@@")
        val body = if (isException) line.substring(2) else line
        if (body.isEmpty()) return

        val optionsIdx = body.lastIndexOf('$').let { idx ->
            if (idx > 0 && !body.startsWith('/')) idx
            else if (idx > 1 && body[idx - 1] == '/') idx
            else if (idx > 0 && !body.endsWith('/')) idx
            else -1
        }

        val patternPart: String
        val options: RuleOptions
        if (optionsIdx != -1) {
            patternPart = body.substring(0, optionsIdx)
            options = parseOptions(body.substring(optionsIdx + 1))
        } else {
            patternPart = body
            options = RuleOptions.EMPTY
        }

        if (options.isUnsupported || patternPart.isEmpty()) return

        if (options.isBadfilter) {
            builder.badfilterPatterns.add(patternPart.lowercase())
            return
        }

        // Skip raw regex literal rules `/.../` (expensive & rare)
        val isRegexLiteral = patternPart.length > 2 &&
            patternPart.startsWith('/') &&
            patternPart.endsWith('/') &&
            patternPart.substring(1, patternPart.length - 1).any {
                it == '\\' || it == '(' || it == '[' || it == '+' || it == '^' || it == '$' || it == '{'
            }
        if (isRegexLiteral) return

        val strippedForLen = patternPart.trim('|', '^', '*')
        if (strippedForLen.length < 4) return

        val hasOptions = options.hasAnyConstraint

        // Case 1: Host-anchored rule `||...`
        if (patternPart.startsWith("||")) {
            val afterAnchor = patternPart.substring(2)
            val endsWithCaret = afterAnchor.endsWith("^")
            val core = if (endsWithCaret) afterAnchor.dropLast(1) else afterAnchor
            if (core.isEmpty() || core.contains("..")) return

            val slashIdx = core.indexOf('/')
            val starIdx = core.indexOf('*')
            val caretIdx = core.indexOf('^')

            // Pure domain rule: `||example.com^` or `||example.com`
            if (slashIdx == -1 && starIdx == -1 && caretIdx == -1) {
                val domain = core.lowercase()
                if (!isValidDomainToken(domain)) return
                if (!hasOptions) {
                    if (isException) builder.fastAllowedDomains.add(domain)
                    else builder.fastBlockedDomains.add(domain)
                } else {
                    builder.addHostRule(
                        domain,
                        NetworkRule(
                            pattern = patternPart.lowercase(),
                            matchMode = MatchMode.HOST_ONLY,
                            isException = isException,
                            options = options,
                            hostAnchor = domain
                        )
                    )
                }
                return
            }

            // Host + path literal prefix (no wildcards or carets): `||example.com/ads/banner`
            if (!endsWithCaret && starIdx == -1 && caretIdx == -1 && slashIdx > 0) {
                val hostPart = core.substring(0, slashIdx).lowercase()
                if (!isValidDomainToken(hostPart)) return
                builder.addHostRule(
                    hostPart,
                    NetworkRule(
                        pattern = core.lowercase(),
                        matchMode = MatchMode.HOST_PREFIX,
                        isException = isException,
                        options = options,
                        hostAnchor = hostPart
                    )
                )
                return
            }

            // Host-anchored rule with wildcard `*` or separator `^` (ZERO Regex!)
            val boundaryIdx = listOf(slashIdx, caretIdx).filter { it > 0 }.minOrNull() ?: -1
            val hostPart = if (boundaryIdx > 0 && (starIdx == -1 || starIdx > boundaryIdx)) {
                core.substring(0, boundaryIdx).lowercase()
            } else null

            val validHost = if (hostPart != null && isValidDomainToken(hostPart)) hostPart else null
            if (validHost != null) {
                builder.addHostRule(
                    validHost,
                    NetworkRule(
                        pattern = afterAnchor.lowercase(),
                        matchMode = MatchMode.HOST_ABP_PATTERN,
                        isException = isException,
                        options = options,
                        hostAnchor = validHost
                    )
                )
            } else if (strippedForLen.length >= 8) {
                builder.addGeneralRule(
                    NetworkRule(
                        pattern = afterAnchor.lowercase(),
                        matchMode = MatchMode.URL_ABP_PATTERN,
                        isException = isException,
                        options = options
                    )
                )
            }
            return
        }

        // Case 2: Exact start anchor `|http://...` or `|https://...`
        if (patternPart.startsWith("|http://", ignoreCase = true) ||
            patternPart.startsWith("|https://", ignoreCase = true)
        ) {
            val clean = patternPart.substring(1).lowercase()
            val hasWild = clean.contains('*') || clean.contains('^') || clean.endsWith('|')
            builder.addGeneralRule(
                NetworkRule(
                    pattern = clean,
                    matchMode = if (hasWild) MatchMode.URL_ABP_PATTERN else MatchMode.URL_PREFIX,
                    isException = isException,
                    options = options
                )
            )
            return
        }

        // Case 3: General path/substring rules (e.g. `/pagead/js/`, `-ad-banner.`)
        if (strippedForLen.length >= 6 && !patternPart.startsWith("|")) {
            val lowerPat = patternPart.lowercase()
            val hasWild = lowerPat.contains('*') || lowerPat.contains('^') || lowerPat.endsWith('|')
            builder.addGeneralRule(
                NetworkRule(
                    pattern = lowerPat,
                    matchMode = if (hasWild) MatchMode.URL_ABP_PATTERN else MatchMode.URL_SUBSTRING,
                    isException = isException,
                    options = options
                )
            )
        }
    }

    private fun parseOptions(rawOptions: String): RuleOptions {
        var thirdParty: Byte = -1
        var includeDomains: ArrayList<String>? = null
        var excludeDomains: ArrayList<String>? = null
        var includeTypesMask = 0
        var excludeTypesMask = 0
        var isImportant = false

        var start = 0
        val len = rawOptions.length
        while (start <= len) {
            val comma = rawOptions.indexOf(',', start).let { if (it == -1) len else it }
            val opt = rawOptions.substring(start, comma).trim().lowercase()
            start = comma + 1
            if (opt.isEmpty()) continue

            when {
                opt == "third-party" || opt == "3p" -> thirdParty = 1
                opt == "~third-party" || opt == "1p" || opt == "first-party" -> thirdParty = 0
                opt == "important" -> isImportant = true
                opt == "badfilter" -> return RuleOptions.BADFILTER
                opt == "match-case" || opt == "all" || opt == "strict1p" || opt == "strict3p" -> {}
                opt.startsWith("domain=") -> {
                    val domainList = opt.substring(7).split('|')
                    for (d in domainList) {
                        val trimmed = d.trim()
                        if (trimmed.isEmpty()) continue
                        if (trimmed.startsWith("~")) {
                            val ex = trimmed.substring(1)
                            if (ex.isNotEmpty()) {
                                if (excludeDomains == null) excludeDomains = ArrayList(2)
                                excludeDomains.add(ex)
                            }
                        } else {
                            if (includeDomains == null) includeDomains = ArrayList(2)
                            includeDomains.add(trimmed)
                        }
                    }
                }
                opt.startsWith("redirect") ||
                    opt.startsWith("csp") ||
                    opt.startsWith("removeparam") ||
                    opt.startsWith("permissions") ||
                    opt.startsWith("replace") ||
                    opt == "generichide" ||
                    opt == "elemhide" ||
                    opt == "ghide" ||
                    opt == "ehide" ||
                    opt == "specifichide" ||
                    opt == "shide" ||
                    opt == "webrtc" ||
                    opt == "websocket" ||
                    opt == "cname" ||
                    opt == "inline-script" ||
                    opt == "inline-font" -> {
                    return RuleOptions.UNSUPPORTED
                }
                else -> {
                    val negated = opt.startsWith("~")
                    val key = if (negated) opt.substring(1) else opt
                    val mapped = mapResourceType(key)
                    if (mapped != null) {
                        if (negated) excludeTypesMask = excludeTypesMask or mapped.bit
                        else includeTypesMask = includeTypesMask or mapped.bit
                    }
                }
            }
        }

        if (thirdParty.toInt() == -1 &&
            includeDomains == null &&
            excludeDomains == null &&
            includeTypesMask == 0 &&
            excludeTypesMask == 0 &&
            !isImportant
        ) {
            return RuleOptions.EMPTY
        }

        return RuleOptions(
            thirdPartyMode = thirdParty,
            includeDomains = includeDomains?.toTypedArray(),
            excludeDomains = excludeDomains?.toTypedArray(),
            includeTypesMask = includeTypesMask,
            excludeTypesMask = excludeTypesMask,
            isImportant = isImportant
        )
    }

    private fun mapResourceType(opt: String): ResourceType? = when (opt) {
        "script" -> ResourceType.SCRIPT
        "image" -> ResourceType.IMAGE
        "stylesheet", "css" -> ResourceType.STYLESHEET
        "xmlhttprequest", "xhr" -> ResourceType.XHR
        "subdocument", "frame" -> ResourceType.SUBDOCUMENT
        "document", "doc" -> ResourceType.DOCUMENT
        "popup" -> ResourceType.POPUP
        "media" -> ResourceType.MEDIA
        "font" -> ResourceType.FONT
        "ping", "beacon" -> ResourceType.PING
        "other", "object" -> ResourceType.OTHER
        else -> null
    }

    private fun findCosmeticSeparator(line: String): Int {
        if (line.contains("#?#") || line.contains("#$#") || line.contains("#@?#") || line.contains("+js(")) {
            return -1
        }
        val exIdx = line.indexOf("#@#")
        if (exIdx != -1) return exIdx
        return line.indexOf("##")
    }

    private fun parseCosmeticRule(line: String, sepIdx: Int, builder: RuleSetBuilder) {
        val isException = line.startsWith("#@#", sepIdx)
        val domainsPart = line.substring(0, sepIdx).trim()
        val selector = line.substring(sepIdx + if (isException) 3 else 2).trim()

        if (selector.isEmpty() || selector.length > 180) return
        if (selector.contains('{') || selector.contains('}') ||
            selector.contains(":has-text(") || selector.contains(":xpath(") ||
            selector.contains(":matches-css") || selector.contains(":upward(") ||
            selector.contains(":remove(") || selector.contains(":style(")
        ) {
            return
        }

        if (domainsPart.isEmpty()) {
            if (!isException && builder.globalCosmeticSelectors.size < MAX_GLOBAL_COSMETIC) {
                builder.globalCosmeticSelectors.add(selector)
            }
            return
        }

        if (!isException && builder.domainCosmeticCount >= MAX_DOMAIN_COSMETIC_TOTAL) {
            return
        }

        val domains = domainsPart.split(',')
        for (rawDomain in domains) {
            val d = rawDomain.trim().lowercase()
            if (d.isEmpty()) continue
            if (d.startsWith("~")) {
                val excluded = d.substring(1)
                if (excluded.isNotEmpty()) {
                    builder.domainCosmeticExceptions.getOrPut(excluded) { HashSet(2) }.add(selector)
                }
            } else if (isException) {
                builder.domainCosmeticExceptions.getOrPut(d) { HashSet(2) }.add(selector)
            } else if (builder.domainCosmeticCount < MAX_DOMAIN_COSMETIC_TOTAL) {
                builder.domainCosmeticSelectors.getOrPut(d) { ArrayList(2) }.add(selector)
                builder.domainCosmeticCount++
            }
        }
    }

    // ── Matching Helpers ──────────────────────────────────────────────────────

    private fun findHostMatch(
        host: String,
        hostAndPath: String,
        fullUrl: String,
        pageHost: String?,
        isThirdParty: Boolean,
        type: ResourceType,
        map: Map<String, List<NetworkRule>>,
        importantOnly: Boolean
    ): NetworkRule? {
        if (map.isEmpty()) return null
        var current = host
        while (current.isNotEmpty()) {
            val list = map[current]
            if (list != null) {
                for (i in list.indices) {
                    val rule = list[i]
                    if (importantOnly && !rule.options.isImportant) continue
                    if (rule.options.matchesContext(pageHost, isThirdParty, type) &&
                        rule.matchesUrl(host, hostAndPath, fullUrl)
                    ) {
                        return rule
                    }
                }
            }
            val dotIdx = current.indexOf('.')
            if (dotIdx != -1 && dotIdx < current.length - 1) {
                current = current.substring(dotIdx + 1)
            } else break
        }
        return null
    }

    private fun findGeneralMatch(
        host: String,
        hostAndPath: String,
        fullUrl: String,
        pageHost: String?,
        isThirdParty: Boolean,
        type: ResourceType,
        rules: List<NetworkRule>
    ): NetworkRule? {
        for (i in rules.indices) {
            val rule = rules[i]
            if (rule.options.matchesContext(pageHost, isThirdParty, type) &&
                rule.matchesUrl(host, hostAndPath, fullUrl)
            ) {
                return rule
            }
        }
        return null
    }

    private fun matchesDomainSet(host: String, domainSet: Set<String>): String? {
        if (domainSet.isEmpty()) return null
        var current = host
        while (current.isNotEmpty()) {
            if (domainSet.contains(current)) return current
            val dotIdx = current.indexOf('.')
            if (dotIdx != -1 && dotIdx < current.length - 1) {
                current = current.substring(dotIdx + 1)
            } else break
        }
        return null
    }

    internal fun matchesAnyDomain(host: String, domains: Set<String>): Boolean {
        return matchesDomainSet(host, domains) != null
    }

    private fun matchesAnyDomainArray(host: String, domains: Array<String>): Boolean {
        for (d in domains) {
            if (host == d || host.endsWith(".$d")) return true
        }
        return false
    }

    private fun <T> collectDomainValues(host: String, map: Map<String, T>, onFound: (T) -> Unit) {
        if (map.isEmpty()) return
        var current = host
        while (current.isNotEmpty()) {
            map[current]?.let(onFound)
            val dotIdx = current.indexOf('.')
            if (dotIdx != -1 && dotIdx < current.length - 1) {
                current = current.substring(dotIdx + 1)
            } else break
        }
    }

    private fun isValidDomainToken(domain: String): Boolean {
        if (domain.length < 4 || !domain.contains('.')) return false
        if (domain.startsWith('.') || domain.endsWith('.')) return false
        return domain.all { it.isLetterOrDigit() || it == '.' || it == '-' }
    }

    private class RuleSetBuilder {
        val fastBlockedDomains = HashSet<String>(4096)
        val fastAllowedDomains = HashSet<String>(256)
        val hostBlockRules = HashMap<String, ArrayList<NetworkRule>>(4096)
        val hostAllowRules = HashMap<String, ArrayList<NetworkRule>>(512)
        val generalBlockRules = ArrayList<NetworkRule>(1024)
        val generalAllowRules = ArrayList<NetworkRule>(256)
        val badfilterPatterns = HashSet<String>(128)

        val globalCosmeticSelectors = LinkedHashSet<String>(512)
        val domainCosmeticSelectors = HashMap<String, ArrayList<String>>(2048)
        val domainCosmeticExceptions = HashMap<String, HashSet<String>>(256)
        var domainCosmeticCount = 0

        fun addHostRule(host: String, rule: NetworkRule) {
            if (rule.isException) {
                hostAllowRules.getOrPut(host) { ArrayList(2) }.add(rule)
            } else {
                hostBlockRules.getOrPut(host) { ArrayList(2) }.add(rule)
            }
        }

        fun addGeneralRule(rule: NetworkRule) {
            if (rule.isException) {
                if (generalAllowRules.size < MAX_GENERAL_RULES) generalAllowRules.add(rule)
            } else {
                if (generalBlockRules.size < MAX_GENERAL_RULES) generalBlockRules.add(rule)
            }
        }

        fun build(): CompiledRuleSet {
            // Apply `$badfilter` cancellations
            if (badfilterPatterns.isNotEmpty()) {
                for (bad in badfilterPatterns) {
                    if (bad.startsWith("||")) {
                        val stripped = bad.substring(2).removeSuffix("^")
                        fastBlockedDomains.remove(stripped)
                        hostBlockRules[stripped]?.removeAll {
                            it.pattern == bad || it.pattern == stripped || "||${it.pattern}" == bad
                        }
                    }
                }
                for (list in hostBlockRules.values) {
                    list.removeAll { it.pattern in badfilterPatterns || "||${it.pattern}" in badfilterPatterns }
                }
                generalBlockRules.removeAll { it.pattern in badfilterPatterns }
            }

            // Trim array backing storage to exact size to save heap
            var hostCount = 0
            for (list in hostBlockRules.values) {
                list.trimToSize()
                hostCount += list.size
            }
            for (list in hostAllowRules.values) {
                list.trimToSize()
                hostCount += list.size
            }
            generalBlockRules.trimToSize()
            generalAllowRules.trimToSize()
            for (list in domainCosmeticSelectors.values) {
                list.trimToSize()
            }

            val totalNet = fastBlockedDomains.size + fastAllowedDomains.size +
                hostCount + generalBlockRules.size + generalAllowRules.size
            val totalCosmetic = globalCosmeticSelectors.size + domainCosmeticCount

            return CompiledRuleSet(
                fastBlockedDomains = fastBlockedDomains,
                fastAllowedDomains = fastAllowedDomains,
                hostBlockRules = hostBlockRules,
                hostAllowRules = hostAllowRules,
                generalBlockRules = generalBlockRules,
                generalAllowRules = generalAllowRules,
                globalCosmeticSelectors = globalCosmeticSelectors.toList(),
                domainCosmeticSelectors = domainCosmeticSelectors,
                domainCosmeticExceptions = domainCosmeticExceptions,
                totalNetworkRules = totalNet,
                totalCosmeticRules = totalCosmetic
            )
        }
    }
}
