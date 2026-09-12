package io.github.jinsu2005.web2dock.security

import java.net.URI

/**
 * Pure-JVM URL, domain, scheme, and intent validation utilities.
 * Kept Android-free so every policy rule can be fast unit-tested with JUnit.
 */
object UrlPolicy {

    enum class UrlSchemeKind {
        HTTP,
        HTTPS,
        INTERNAL_WEB, // about:blank, blob:, data:, javascript:
        INTENT,       // intent://
        EXTERNAL_APP, // mailto:, tel:, sms:, geo:, market:, custom app schemes
        BLOCKED       // file://, content://, malformed
    }

    private val VALID_APP_ID_REGEX = Regex("^[a-zA-Z0-9_-]{1,80}$")

    // Common multi-part public suffixes so eTLD+1 comparisons work reliably without a huge PSL file
    private val MULTI_PART_TLDS = setOf(
        "co.uk", "org.uk", "ac.uk", "gov.uk",
        "com.au", "net.au", "org.au",
        "co.jp", "ne.jp", "or.jp",
        "co.in", "org.in", "net.in", "gov.in",
        "com.br", "com.mx", "com.tr", "com.sg", "com.hk", "com.tw",
        "co.kr", "co.nz", "co.za", "co.id", "co.il", "co.th",
        "com.cn", "com.ar", "com.ua", "com.vn", "com.ph", "com.my"
    )

    fun isValidAppId(appId: String?): Boolean {
        if (appId.isNullOrBlank()) return false
        return VALID_APP_ID_REGEX.matches(appId)
    }

    fun classifyUrl(rawUrl: String?): UrlSchemeKind {
        if (rawUrl.isNullOrBlank()) return UrlSchemeKind.BLOCKED
        val trimmed = rawUrl.trim()
        val lower = trimmed.lowercase()
        return when {
            lower.startsWith("https://") -> UrlSchemeKind.HTTPS
            lower.startsWith("http://") -> UrlSchemeKind.HTTP
            lower == "about:blank" ||
                lower.startsWith("about:srcdoc") ||
                lower.startsWith("blob:") ||
                lower.startsWith("data:") ||
                lower.startsWith("javascript:") -> UrlSchemeKind.INTERNAL_WEB
            lower.startsWith("intent://") || lower.startsWith("intent:") -> UrlSchemeKind.INTENT
            lower.startsWith("file://") ||
                lower.startsWith("content://") ||
                lower.startsWith("android-app://") -> UrlSchemeKind.BLOCKED
            lower.contains(":") -> {
                val scheme = lower.substringBefore(':')
                if (scheme.matches(Regex("^[a-z][a-z0-9+.-]*$"))) {
                    UrlSchemeKind.EXTERNAL_APP
                } else {
                    UrlSchemeKind.BLOCKED
                }
            }
            else -> UrlSchemeKind.BLOCKED
        }
    }

    /**
     * Extracts normalized lowercase hostname from a URL string without Android Uri.
     */
    fun extractHost(url: String?): String? {
        if (url.isNullOrBlank()) return null
        val trimmed = url.trim()
        try {
            val uri = URI(trimmed)
            if (!uri.host.isNullOrBlank()) {
                return uri.host.lowercase().trimEnd('.')
            }
        } catch (_: Exception) {
            // Fall through to manual extraction for non-strict URLs
        }
        val schemeIdx = trimmed.indexOf("://")
        val afterScheme = if (schemeIdx != -1) trimmed.substring(schemeIdx + 3) else return null
        val authorityEnd = afterScheme.indexOfAny(charArrayOf('/', '?', '#'))
        val authority = if (authorityEnd != -1) afterScheme.substring(0, authorityEnd) else afterScheme
        val withoutUser = authority.substringAfterLast('@')
        val hostPart = if (withoutUser.startsWith("[")) {
            withoutUser.substringBefore(']') + "]"
        } else {
            withoutUser.substringBefore(':')
        }
        val clean = hostPart.lowercase().trimEnd('.')
        return clean.ifEmpty { null }
    }

    /**
     * Computes registrable domain (eTLD+1) for accurate 1st-party vs 3rd-party
     * and same-site link checks (e.g., m.youtube.com & www.youtube.com -> youtube.com).
     */
    fun registrableDomain(host: String?): String {
        if (host.isNullOrBlank()) return ""
        val clean = host.lowercase().trimEnd('.')
        if (clean == "localhost" || isIpAddress(clean)) return clean
        val parts = clean.split('.')
        if (parts.size <= 2) return clean
        val lastTwo = "${parts[parts.size - 2]}.${parts[parts.size - 1]}"
        return if (MULTI_PART_TLDS.contains(lastTwo) && parts.size >= 3) {
            "${parts[parts.size - 3]}.$lastTwo"
        } else {
            lastTwo
        }
    }

    fun isSameSite(urlOrHostA: String?, urlOrHostB: String?): Boolean {
        val hostA = if (urlOrHostA?.contains("://") == true) extractHost(urlOrHostA) else urlOrHostA?.lowercase()
        val hostB = if (urlOrHostB?.contains("://") == true) extractHost(urlOrHostB) else urlOrHostB?.lowercase()
        if (hostA.isNullOrBlank() || hostB.isNullOrBlank()) return false
        if (hostA == hostB) return true
        return registrableDomain(hostA) == registrableDomain(hostB)
    }

    fun isPrivateOrLocalHost(host: String?): Boolean {
        if (host.isNullOrBlank()) return false
        val h = host.lowercase()
        if (h == "localhost" || h == "127.0.0.1" || h == "::1" || h == "[::1]" || h.endsWith(".local")) {
            return true
        }
        if (h.startsWith("10.") || h.startsWith("192.168.")) return true
        if (h.startsWith("172.")) {
            val second = h.split('.').getOrNull(1)?.toIntOrNull()
            if (second != null && second in 16..31) return true
        }
        return false
    }

    /**
     * Upgrades http:// URLs to https:// when HTTPS-Only mode is enabled,
     * skipping local/private hosts and explicitly exempted hosts.
     * Returns upgraded URL or null if no upgrade is needed.
     */
    fun upgradeToHttpsIfNeeded(
        url: String,
        httpsOnlyEnabled: Boolean,
        httpExemptHosts: Set<String> = emptySet()
    ): String? {
        if (!httpsOnlyEnabled) return null
        if (!url.startsWith("http://", ignoreCase = true)) return null
        val host = extractHost(url) ?: return null
        if (isPrivateOrLocalHost(host)) return null
        if (httpExemptHosts.contains(host)) return null
        return "https://" + url.substring(7)
    }

    /**
     * Builds a clean Chrome-compatible User-Agent from the device's real System WebView UA
     * by removing WebView markers ("; wv" and "Version/x.x") without hardcoding stale Chrome versions.
     */
    fun buildCleanMobileUserAgent(defaultWebViewUa: String): String {
        if (defaultWebViewUa.isBlank()) return defaultWebViewUa
        return defaultWebViewUa
            .replace("; wv)", ")")
            .replace("; wv;", ";")
            .replace(Regex("\\s*Version/[0-9.]+"), "")
            .replace(Regex("\\s{2,}"), " ")
            .trim()
    }

    /**
     * Dynamically constructs a modern Linux Desktop Chrome UA matching the device's
     * actual installed Chromium major version.
     */
    fun buildDesktopUserAgent(defaultWebViewUa: String): String {
        val chromeMatch = Regex("Chrome/([0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+)").find(defaultWebViewUa)
        val chromeVersion = chromeMatch?.groupValues?.getOrNull(1) ?: "134.0.0.0"
        return "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/$chromeVersion Safari/537.36"
    }

    fun escapeHtml(input: String): String {
        val sb = StringBuilder(input.length + 16)
        for (ch in input) {
            when (ch) {
                '&' -> sb.append("&amp;")
                '<' -> sb.append("&lt;")
                '>' -> sb.append("&gt;")
                '"' -> sb.append("&quot;")
                '\'' -> sb.append("&#39;")
                else -> sb.append(ch)
            }
        }
        return sb.toString()
    }

    private fun isIpAddress(host: String): Boolean {
        if (host.contains(':')) return true // IPv6
        return host.matches(Regex("^\\d{1,3}(\\.\\d{1,3}){3}$"))
    }
}
