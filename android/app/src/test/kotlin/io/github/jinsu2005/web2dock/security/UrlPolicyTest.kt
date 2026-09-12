package io.github.jinsu2005.web2dock.security

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class UrlPolicyTest {

    @Test
    fun validatesAppIdsStrictly() {
        assertTrue(UrlPolicy.isValidAppId("1719684000000"))
        assertTrue(UrlPolicy.isValidAppId("app_my-site-1"))
        assertFalse(UrlPolicy.isValidAppId(""))
        assertFalse(UrlPolicy.isValidAppId(null))
        assertFalse(UrlPolicy.isValidAppId("../etc/passwd"))
        assertFalse(UrlPolicy.isValidAppId("id with spaces"))
        assertFalse(UrlPolicy.isValidAppId("a".repeat(100)))
    }

    @Test
    fun classifiesUrlSchemesSafely() {
        assertEquals(UrlPolicy.UrlSchemeKind.HTTPS, UrlPolicy.classifyUrl("https://example.com"))
        assertEquals(UrlPolicy.UrlSchemeKind.HTTP, UrlPolicy.classifyUrl("http://example.com"))
        assertEquals(UrlPolicy.UrlSchemeKind.INTERNAL_WEB, UrlPolicy.classifyUrl("about:blank"))
        assertEquals(UrlPolicy.UrlSchemeKind.INTERNAL_WEB, UrlPolicy.classifyUrl("blob:https://site.com/123"))
        assertEquals(UrlPolicy.UrlSchemeKind.INTERNAL_WEB, UrlPolicy.classifyUrl("data:text/html,hi"))
        assertEquals(UrlPolicy.UrlSchemeKind.INTENT, UrlPolicy.classifyUrl("intent://scan/#Intent;scheme=zxing;end"))
        assertEquals(UrlPolicy.UrlSchemeKind.EXTERNAL_APP, UrlPolicy.classifyUrl("mailto:test@example.com"))
        assertEquals(UrlPolicy.UrlSchemeKind.EXTERNAL_APP, UrlPolicy.classifyUrl("tel:+123456789"))
        assertEquals(UrlPolicy.UrlSchemeKind.BLOCKED, UrlPolicy.classifyUrl("file:///etc/hosts"))
        assertEquals(UrlPolicy.UrlSchemeKind.BLOCKED, UrlPolicy.classifyUrl("content://com.secret.provider/data"))
        assertEquals(UrlPolicy.UrlSchemeKind.BLOCKED, UrlPolicy.classifyUrl("android-app://com.example"))
    }

    @Test
    fun detectsSameSiteAcrossSubdomainsAndMultiPartTlds() {
        assertTrue(UrlPolicy.isSameSite("https://m.youtube.com/watch", "https://www.youtube.com/"))
        assertTrue(UrlPolicy.isSameSite("https://news.bbc.co.uk/world", "https://www.bbc.co.uk"))
        assertFalse(UrlPolicy.isSameSite("https://evil.co.uk", "https://bbc.co.uk"))
        assertFalse(UrlPolicy.isSameSite("https://google.com", "https://github.com"))
    }

    @Test
    fun upgradesPublicHttpAndSkipsLocalAndExemptHosts() {
        assertEquals(
            "https://example.com/path?a=1",
            UrlPolicy.upgradeToHttpsIfNeeded("http://example.com/path?a=1", httpsOnlyEnabled = true)
        )
        assertNull(UrlPolicy.upgradeToHttpsIfNeeded("https://example.com/", httpsOnlyEnabled = true))
        assertNull(UrlPolicy.upgradeToHttpsIfNeeded("http://example.com/", httpsOnlyEnabled = false))
        assertNull(UrlPolicy.upgradeToHttpsIfNeeded("http://localhost:8080/", httpsOnlyEnabled = true))
        assertNull(UrlPolicy.upgradeToHttpsIfNeeded("http://192.168.1.1/admin", httpsOnlyEnabled = true))
        assertNull(
            UrlPolicy.upgradeToHttpsIfNeeded(
                "http://legacy.org/page",
                httpsOnlyEnabled = true,
                httpExemptHosts = setOf("legacy.org")
            )
        )
    }

    @Test
    fun buildsCleanMobileAndDynamicDesktopUserAgents() {
        val raw = "Mozilla/5.0 (Linux; Android 15; Pixel 9; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/133.0.6943.50 Mobile Safari/537.36"
        val mobile = UrlPolicy.buildCleanMobileUserAgent(raw)
        assertFalse(mobile.contains("; wv"))
        assertFalse(mobile.contains("Version/4.0"))
        assertTrue(mobile.contains("Chrome/133.0.6943.50"))

        val desktop = UrlPolicy.buildDesktopUserAgent(raw)
        assertTrue(desktop.contains("X11; Linux x86_64"))
        assertTrue(desktop.contains("Chrome/133.0.6943.50"))
    }

    @Test
    fun escapesHtmlSafely() {
        assertEquals(
            "&lt;script&gt;&quot;alert(&#39;x&#39;)&quot;&lt;/script&gt;",
            UrlPolicy.escapeHtml("<script>\"alert('x')\"</script>")
        )
    }
}
