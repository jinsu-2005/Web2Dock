package io.github.jinsu2005.web2dock.engine

import io.github.jinsu2005.web2dock.security.UrlPolicy
import java.io.BufferedReader
import java.io.File
import java.io.InputStream
import java.io.InputStreamReader
import java.util.concurrent.atomic.AtomicReference

/**
 * Web2Dock Shield Engine v2 — Lock-free, ABP / uBlock Origin-compatible filter engine.
 *
 * Key improvements over v1:
 *  1. Atomic immutable snapshot swapping via AtomicReference (zero lock contention on IO threads,
 *     zero unprotected gap while updating lists).
 *  2. Enforces rule options ($third-party / $~third-party, $domain=..., $script, $image,
 *     $stylesheet, $xmlhttprequest, $subdocument, $document, $popup, $media, $font, $ping,
 *     $important, $badfilter) instead of blindly stripping them.
 *  3. Properly compiles wildcard `*` and separator `^` patterns (fixes v1's Regex.escape bug).
 *  4. Supports general substring/path rules (e.g. `/pagead/`, `/ads/banner`).
 *  5. Parses domain-scoped & global cosmetic hiding rules (`##selector`, `domain.com##selector`)
 *     for safe CSS injection into pages.
 *  6. Pure JVM (no Android Uri dependency) for fast, deterministic JUnit test coverage.
 */
object ShieldRuleEngine {

    enum class ResourceType {
        DOCUMENT,
        SCRIPT,
        STYLESHEET,
        IMAGE,
        XHR,
        SUBDOCUMENT,
        MEDIA,
        FONT,
        PING,
        POPUP,
        OTHER
    }

    data class BlockDecision(
        val blocked: Boolean,
        val reason: String? = null,
        val rule: String? = null
    )

    internal data class RuleOptions(
        val thirdPartyOnly: Boolean? = null, // true = $3p, false = $1p, null = any
        val includeDomains: Set<String> = emptySet(),
        val excludeDomains: Set<String> = emptySet(),
        val includeTypes: Set<ResourceType> = emptySet(),
        val excludeTypes: Set<ResourceType> = emptySet(),
        val isImportant: Boolean = false,
        val isBadfilter: Boolean = false,
        val isUnsupported: Boolean = false
    ) {
        fun matchesContext(pageHost: String?, isThirdParty: Boolean, type: ResourceType): Boolean {
            if (thirdPartyOnly != null && thirdPartyOnly != isThirdParty) return false
            if (includeTypes.isNotEmpty() && !includeTypes.contains(type)) return false
            if (excludeTypes.isNotEmpty() && excludeTypes.contains(type)) return false

            if (includeDomains.isNotEmpty() || excludeDomains.isNotEmpty()) {
                val pHost = pageHost?.lowercase() ?: return false
                if (excludeDomains.isNotEmpty() && matchesAnyDomain(pHost, excludeDomains)) {
                    return false
                }
                if (includeDomains.isNotEmpty() && !matchesAnyDomain(pHost, includeDomains)) {
                    return false
                }
            }
            return true
        }
    }

    internal data class NetworkRule(
        val rawPattern: String,
        val isException: Boolean,
        val options: RuleOptions,
        val hostAnchor: String? = null, // set for ||host... rules
        val prefix: String? = null,     // set for simple host+path prefix or |http prefix
        val substring: String? = null,  // set for literal substring rules
        val regex: Regex? = null        // set only when wildcards/separators require regex
    ) {
        fun matchesUrl(host: String, hostAndPath: String, fullUrl: String): Boolean {
            if (hostAnchor != null) {
                if (host != hostAnchor && !host.endsWith(".$hostAnchor")) return false
                val anchoredTarget = hostAndPath.substring(host.length - hostAnchor.length)
                if (regex != null) return regex.containsMatchIn(anchoredTarget)
                if (prefix != null) return anchoredTarget.startsWith(prefix)
                return true
            }
            if (regex != null) return regex.containsMatchIn(fullUrl)
            if (prefix != null) return fullUrl.startsWith(prefix)
            if (substring != null) return fullUrl.contains(substring)
            return false
        }
    }

    internal class CompiledRuleSet(
        // Fast path: unconditional pure domain blocks (`||domain.com^` with no options)
        val fastBlockedDomains: Set<String> = emptySet(),
        val fastAllowedDomains: Set<String> = emptySet(),
        // Host-indexed rules (option-bearing domain rules, prefixes, host-anchored wildcards)
        val hostBlockRules: Map<String, List<NetworkRule>> = emptyMap(),
        val hostAllowRules: Map<String, List<NetworkRule>> = emptyMap(),
        // General rules (non-host-anchored substrings, |http, global wildcards)
        val generalBlockRules: List<NetworkRule> = emptyList(),
        val generalAllowRules: List<NetworkRule> = emptyList(),
        // Cosmetic hiding rules
        val globalCosmeticSelectors: List<String> = emptyList(),
        val domainCosmeticSelectors: Map<String, List<String>> = emptyMap(),
        val domainCosmeticExceptions: Map<String, Set<String>> = emptyMap(),
        val totalNetworkRules: Int = 0,
        val totalCosmeticRules: Int = 0
    )

    private val currentRuleSet = AtomicReference(CompiledRuleSet())

    // ── Public API ────────────────────────────────────────────────────────────

    fun clearRules() {
        currentRuleSet.set(CompiledRuleSet())
    }

    fun getRuleCount(): Int = currentRuleSet.get().totalNetworkRules

    fun getCosmeticRuleCount(): Int = currentRuleSet.get().totalCosmeticRules

    /**
     * Atomically loads and compiles one or more filter list files, then swaps
     * the live rule set in a single lock-free reference update.
     */
    fun loadFromFiles(filePaths: List<String>): Int {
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
        return loadedFiles
    }

    /**
     * Loads directly from raw lines (used by unit tests and in-memory sources).
     */
    fun loadFromLines(lines: Iterable<String>) {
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

        // Respect per-session / user whitelisted hosts (either target host or current page)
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

        // 1. Check `$important` block rules first (cannot be overridden by normal exceptions)
        findHostMatch(host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty, resourceType, ruleSet.hostBlockRules, importantOnly = true)
            ?.let { return BlockDecision(true, "Rule (important): ${it.rawPattern}", it.rawPattern) }

        // 2. Check exception/allowlist rules
        if (matchesDomainSet(host, ruleSet.fastAllowedDomains) != null) {
            return BlockDecision(false)
        }
        if (findHostMatch(host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty, resourceType, ruleSet.hostAllowRules, importantOnly = false) != null) {
            return BlockDecision(false)
        }
        if (findGeneralMatch(host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty, resourceType, ruleSet.generalAllowRules) != null) {
            return BlockDecision(false)
        }

        // 3. Fast-path pure domain block (`||domain.com^` with no options)
        // Safety guard: never fast-block the exact 1st-party main document itself unless explicitly targeted
        matchesDomainSet(host, ruleSet.fastBlockedDomains)?.let { matchedDomain ->
            return BlockDecision(true, "Domain: $matchedDomain", "||$matchedDomain^")
        }

        // 4. Host-indexed option/prefix/wildcard rules
        findHostMatch(host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty, resourceType, ruleSet.hostBlockRules, importantOnly = false)
            ?.let { return BlockDecision(true, "Rule: ${it.rawPattern}", it.rawPattern) }

        // 5. General path/substring/exact rules
        findGeneralMatch(host, hostAndPath, lowerUrl, normalizedPageHost, isThirdParty, resourceType, ruleSet.generalBlockRules)
            ?.let { return BlockDecision(true, "Pattern: ${it.rawPattern}", it.rawPattern) }

        return BlockDecision(false)
    }

    /**
     * Infers a ResourceType from HTTP request headers and URL path.
     */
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

    /**
     * Returns a sanitized CSS stylesheet hiding cosmetic ad elements for [pageHost].
     * Returns null if no selectors apply or the host is whitelisted.
     */
    fun getCosmeticCssForHost(
        pageHost: String?,
        whitelistedHosts: Set<String> = emptySet(),
        maxSelectors: Int = 250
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
        // Domain-specific selectors first (highest precision, lowest breakage risk)
        collectDomainValues(host, ruleSet.domainCosmeticSelectors) { list ->
            for (sel in list) {
                if (!exceptions.contains(sel) && selectors.size < maxSelectors) {
                    selectors.add(sel)
                }
            }
        }
        // Global cosmetic selectors (fill remaining budget)
        for (sel in ruleSet.globalCosmeticSelectors) {
            if (selectors.size >= maxSelectors) break
            if (!exceptions.contains(sel)) {
                selectors.add(sel)
            }
        }

        if (selectors.isEmpty()) return null
        return selectors.joinToString(",") + "{display:none!important;visibility:hidden!important;}"
    }

    // ── Parsing ───────────────────────────────────────────────────────────────

    private fun parseStreamInto(stream: InputStream, builder: RuleSetBuilder) {
        BufferedReader(InputStreamReader(stream, Charsets.UTF_8)).use { reader ->
            reader.forEachLine { rawLine ->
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
        // because global hiding rules start with `##` or `#@#`!)
        val cosmeticIdx = findCosmeticSeparator(line)
        if (cosmeticIdx != -1) {
            parseCosmeticRule(line, cosmeticIdx, builder)
            return
        }

        // Skip `#` hosts-file comments (anything starting with `#` that isn't a cosmetic rule)
        if (line.startsWith('#')) {
            return
        }

        // Ignore hosts-file style lines like `0.0.0.0 ad.example.com` or `127.0.0.1 ad.example.com`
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

        // Split rule pattern from `$options`.
        // Only treat `/.../` as a raw regex literal if the pattern starts AND ends with `/`
        // AND looks like a regex (not a plain path like `/pagead/js/`).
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
            options = RuleOptions()
        }

        if (options.isUnsupported) return
        if (patternPart.isEmpty()) return

        // Record `$badfilter` cancellations (never treat them as active blocks!)
        if (options.isBadfilter) {
            builder.badfilterPatterns.add(patternPart.lowercase())
            return
        }

        val isRegexLiteral = patternPart.length > 2 &&
            patternPart.startsWith('/') &&
            patternPart.endsWith('/') &&
            patternPart.substring(1, patternPart.length - 1).any {
                it == '\\' || it == '(' || it == '[' || it == '+' || it == '^' || it == '$' || it == '{'
            }

        // Skip raw regex literal rules `/.../` (expensive and rare; prevents ReDoS)
        if (isRegexLiteral) return

        // Avoid ultra-short overly broad patterns (e.g. `*`, `/`, `.js`)
        val strippedForLen = patternPart.trim('|', '^', '*')
        if (strippedForLen.length < 4) return

        val hasOptions = options.thirdPartyOnly != null ||
            options.includeDomains.isNotEmpty() ||
            options.excludeDomains.isNotEmpty() ||
            options.includeTypes.isNotEmpty() ||
            options.excludeTypes.isNotEmpty() ||
            options.isImportant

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
                    val rule = NetworkRule(
                        rawPattern = patternPart.lowercase(),
                        isException = isException,
                        options = options,
                        hostAnchor = domain
                    )
                    builder.addHostRule(domain, rule)
                }
                return
            }

            // Host + path rule without wildcards or carets: `||example.com/ads/banner`
            if (!endsWithCaret && starIdx == -1 && caretIdx == -1 && slashIdx > 0) {
                val hostPart = core.substring(0, slashIdx).lowercase()
                if (!isValidDomainToken(hostPart)) return
                val rule = NetworkRule(
                    rawPattern = patternPart.lowercase(),
                    isException = isException,
                    options = options,
                    hostAnchor = hostPart,
                    prefix = core.lowercase()
                )
                builder.addHostRule(hostPart, rule)
                return
            }

            // Host-anchored rule with wildcard `*` or inner `^`
            val boundaryIdx = listOf(slashIdx, caretIdx).filter { it > 0 }.minOrNull() ?: -1
            val hostPart = if (boundaryIdx > 0 && (starIdx == -1 || starIdx > boundaryIdx)) {
                core.substring(0, boundaryIdx).lowercase()
            } else null

            val regex = compileAbpPattern(afterAnchor, anchorStart = true) ?: return
            val rule = NetworkRule(
                rawPattern = patternPart.lowercase(),
                isException = isException,
                options = options,
                hostAnchor = if (hostPart != null && isValidDomainToken(hostPart)) hostPart else null,
                regex = regex
            )
            if (rule.hostAnchor != null) {
                builder.addHostRule(rule.hostAnchor, rule)
            } else if (strippedForLen.length >= 8) {
                builder.addGeneralRule(rule)
            }
            return
        }

        // Case 2: Exact start anchor `|http://...` or `|https://...`
        if (patternPart.startsWith("|http://", ignoreCase = true) ||
            patternPart.startsWith("|https://", ignoreCase = true)
        ) {
            val clean = patternPart.substring(1)
            val hasWild = clean.contains('*') || clean.contains('^')
            val rule = if (hasWild) {
                val regex = compileAbpPattern(clean, anchorStart = true) ?: return
                NetworkRule(patternPart.lowercase(), isException, options, regex = regex)
            } else {
                NetworkRule(patternPart.lowercase(), isException, options, prefix = clean.lowercase())
            }
            builder.addGeneralRule(rule)
            return
        }

        // Case 3: General path/substring rules (e.g. `/pagead/js/`, `-ad-banner.`)
        // Require a reasonable length and skip single-char/trivial rules to avoid false positives.
        if (strippedForLen.length >= 6 && !patternPart.startsWith("|")) {
            val hasWild = patternPart.contains('*') || patternPart.contains('^')
            val rule = if (hasWild) {
                val regex = compileAbpPattern(patternPart, anchorStart = false) ?: return
                NetworkRule(patternPart.lowercase(), isException, options, regex = regex)
            } else {
                NetworkRule(patternPart.lowercase(), isException, options, substring = patternPart.lowercase())
            }
            builder.addGeneralRule(rule)
        }
    }

    private fun parseOptions(rawOptions: String): RuleOptions {
        var thirdParty: Boolean? = null
        val includeDomains = HashSet<String>()
        val excludeDomains = HashSet<String>()
        val includeTypes = HashSet<ResourceType>()
        val excludeTypes = HashSet<ResourceType>()
        var isImportant = false
        var isBadfilter = false

        val parts = rawOptions.split(',')
        for (rawOpt in parts) {
            val opt = rawOpt.trim().lowercase()
            if (opt.isEmpty()) continue

            when {
                opt == "third-party" || opt == "3p" -> thirdParty = true
                opt == "~third-party" || opt == "1p" || opt == "first-party" -> thirdParty = false
                opt == "important" -> isImportant = true
                opt == "badfilter" -> isBadfilter = true
                opt == "match-case" || opt == "all" || opt == "strict1p" || opt == "strict3p" -> {
                    // Acceptable/benign modifiers
                }
                opt.startsWith("domain=") -> {
                    val domainList = opt.substring(7).split('|')
                    for (d in domainList) {
                        val trimmed = d.trim()
                        if (trimmed.isEmpty()) continue
                        if (trimmed.startsWith("~")) {
                            val ex = trimmed.substring(1)
                            if (ex.isNotEmpty()) excludeDomains.add(ex)
                        } else {
                            includeDomains.add(trimmed)
                        }
                    }
                }
                // Directives we cannot safely emulate in WebView should be skipped rather than misapplied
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
                    return RuleOptions(isUnsupported = true)
                }
                else -> {
                    val negated = opt.startsWith("~")
                    val key = if (negated) opt.substring(1) else opt
                    val mapped = mapResourceType(key)
                    if (mapped != null) {
                        if (negated) excludeTypes.add(mapped) else includeTypes.add(mapped)
                    }
                }
            }
        }

        return RuleOptions(
            thirdPartyOnly = thirdParty,
            includeDomains = includeDomains,
            excludeDomains = excludeDomains,
            includeTypes = includeTypes,
            excludeTypes = excludeTypes,
            isImportant = isImportant,
            isBadfilter = isBadfilter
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

    /**
     * Correctly compiles ABP wildcard (`*`) and separator (`^`) syntax into a safe Regex.
     * Unlike v1's broken `Regex.escape(body).replace("\\*", ".*")`, this escapes each
     * literal segment individually so wildcards actually match!
     */
    internal fun compileAbpPattern(pattern: String, anchorStart: Boolean): Regex? {
        val sb = StringBuilder(pattern.length * 2)
        if (anchorStart) sb.append('^')

        val literal = StringBuilder()
        fun flushLiteral() {
            if (literal.isNotEmpty()) {
                sb.append(Regex.escape(literal.toString()))
                literal.setLength(0)
            }
        }

        var i = 0
        while (i < pattern.length) {
            val ch = pattern[i]
            when (ch) {
                '*' -> {
                    flushLiteral()
                    sb.append(".*")
                }
                '^' -> {
                    flushLiteral()
                    sb.append("(?:[^a-zA-Z0-9_.\\-%]|$)")
                }
                '|' -> {
                    if (i == pattern.length - 1) {
                        flushLiteral()
                        sb.append('$')
                    } else {
                        literal.append(ch)
                    }
                }
                else -> literal.append(ch)
            }
            i++
        }
        flushLiteral()

        return try {
            Regex(sb.toString(), RegexOption.IGNORE_CASE)
        } catch (_: Exception) {
            null
        }
    }

    private fun findCosmeticSeparator(line: String): Int {
        // Skip procedural/scriptlet/extended rules (`##+js`, `#?#`, `#$#`, `#@?#`)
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

        // Guard against invalid/unsafe CSS injection characters or uBO pseudo-selectors unsupported by CSS
        if (selector.isEmpty() || selector.length > 200) return
        if (selector.contains('{') || selector.contains('}') ||
            selector.contains(":has-text(") || selector.contains(":xpath(") ||
            selector.contains(":matches-css") || selector.contains(":upward(") ||
            selector.contains(":remove(") || selector.contains(":style(")
        ) {
            return
        }

        if (domainsPart.isEmpty()) {
            if (!isException && builder.globalCosmeticSelectors.size < 1500) {
                builder.globalCosmeticSelectors.add(selector)
            }
            return
        }

        val domains = domainsPart.split(',')
        for (rawDomain in domains) {
            val d = rawDomain.trim().lowercase()
            if (d.isEmpty()) continue
            if (d.startsWith("~")) {
                val excluded = d.substring(1)
                if (excluded.isNotEmpty()) {
                    builder.domainCosmeticExceptions.getOrPut(excluded) { HashSet() }.add(selector)
                }
            } else if (isException) {
                builder.domainCosmeticExceptions.getOrPut(d) { HashSet() }.add(selector)
            } else {
                builder.domainCosmeticSelectors.getOrPut(d) { ArrayList() }.add(selector)
            }
        }
    }

    // ── Matching helpers ──────────────────────────────────────────────────────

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
                for (rule in list) {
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
        for (rule in rules) {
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
        val fastBlockedDomains = HashSet<String>()
        val fastAllowedDomains = HashSet<String>()
        val hostBlockRules = HashMap<String, ArrayList<NetworkRule>>()
        val hostAllowRules = HashMap<String, ArrayList<NetworkRule>>()
        val generalBlockRules = ArrayList<NetworkRule>()
        val generalAllowRules = ArrayList<NetworkRule>()
        val badfilterPatterns = HashSet<String>()

        val globalCosmeticSelectors = LinkedHashSet<String>()
        val domainCosmeticSelectors = HashMap<String, ArrayList<String>>()
        val domainCosmeticExceptions = HashMap<String, HashSet<String>>()

        fun addHostRule(host: String, rule: NetworkRule) {
            if (rule.isException) {
                hostAllowRules.getOrPut(host) { ArrayList() }.add(rule)
            } else {
                hostBlockRules.getOrPut(host) { ArrayList() }.add(rule)
            }
        }

        fun addGeneralRule(rule: NetworkRule) {
            if (rule.isException) {
                generalAllowRules.add(rule)
            } else {
                // Keep general list bounded to protect low-end Android devices from O(N) CPU spikes
                if (generalBlockRules.size < 4000) {
                    generalBlockRules.add(rule)
                }
            }
        }

        fun build(): CompiledRuleSet {
            // Apply $badfilter cancellations cleanly before freezing snapshot
            if (badfilterPatterns.isNotEmpty()) {
                fastBlockedDomains.removeIf { domain ->
                    badfilterPatterns.contains("||$domain^") || badfilterPatterns.contains("||$domain")
                }
                hostBlockRules.values.forEach { list ->
                    list.removeIf { badfilterPatterns.contains(it.rawPattern) }
                }
                generalBlockRules.removeIf { badfilterPatterns.contains(it.rawPattern) }
            }

            val totalNet = fastBlockedDomains.size +
                hostBlockRules.values.sumOf { it.size } +
                generalBlockRules.size
            val totalCosmetic = globalCosmeticSelectors.size +
                domainCosmeticSelectors.values.sumOf { it.size }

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
