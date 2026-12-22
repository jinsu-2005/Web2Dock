package io.github.jinsu2005.web2dock.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ShieldRuleEngineTest {

    @Before
    fun setUp() {
        ShieldRuleEngine.clearRules()
    }

    @Test
    fun blocksExactDomainAndSubdomainsOnly() {
        ShieldRuleEngine.loadFromLines(listOf("||doubleclick.net^"))

        assertTrue(ShieldRuleEngine.evaluateRequest("https://doubleclick.net/ad.js", "news.com").blocked)
        assertTrue(ShieldRuleEngine.evaluateRequest("https://stats.g.doubleclick.net/r/collect", "news.com").blocked)
        assertFalse(ShieldRuleEngine.evaluateRequest("https://mydoubleclick.net/app.js", "news.com").blocked)
    }

    @Test
    fun wildcardRulesActuallyMatchUrls() {
        ShieldRuleEngine.loadFromLines(
            listOf(
                "||cdn.example.com/ad*banner.js",
                "||track.io/px^"
            )
        )

        assertTrue(ShieldRuleEngine.evaluateRequest("https://cdn.example.com/ad_top_banner.js", "site.org").blocked)
        assertFalse(ShieldRuleEngine.evaluateRequest("https://cdn.example.com/app.js", "site.org").blocked)

        assertTrue(ShieldRuleEngine.evaluateRequest("https://track.io/px?id=123", "site.org").blocked)
        assertTrue(ShieldRuleEngine.evaluateRequest("https://track.io/px/", "site.org").blocked)
        assertFalse(ShieldRuleEngine.evaluateRequest("https://track.io/px2/info", "site.org").blocked)
    }

    @Test
    fun enforcesThirdPartyOptionWithoutBreakingFirstParty() {
        ShieldRuleEngine.loadFromLines(listOf("||analytics.example.com^\$third-party"))

        // Blocked on a different site
        assertTrue(
            ShieldRuleEngine.evaluateRequest(
                url = "https://analytics.example.com/collect.js",
                pageHost = "shop.org",
                resourceType = ShieldRuleEngine.ResourceType.SCRIPT
            ).blocked
        )

        // Allowed on same site (1st-party)
        assertFalse(
            ShieldRuleEngine.evaluateRequest(
                url = "https://analytics.example.com/dashboard",
                pageHost = "www.example.com",
                resourceType = ShieldRuleEngine.ResourceType.DOCUMENT
            ).blocked
        )
    }

    @Test
    fun enforcesDomainScopedRulesAndNegatedDomains() {
        ShieldRuleEngine.loadFromLines(
            listOf(
                "||ads.cdn.org^\$domain=news.com|~trusted.news.com"
            )
        )

        assertTrue(ShieldRuleEngine.evaluateRequest("https://ads.cdn.org/a.js", "news.com").blocked)
        assertFalse(ShieldRuleEngine.evaluateRequest("https://ads.cdn.org/a.js", "trusted.news.com").blocked)
        assertFalse(ShieldRuleEngine.evaluateRequest("https://ads.cdn.org/a.js", "other.org").blocked)
    }

    @Test
    fun enforcesResourceTypeOptions() {
        ShieldRuleEngine.loadFromLines(listOf("||media.site.com^\$script,image"))

        assertTrue(
            ShieldRuleEngine.evaluateRequest(
                "https://media.site.com/a.js",
                "foo.com",
                ShieldRuleEngine.ResourceType.SCRIPT
            ).blocked
        )
        assertTrue(
            ShieldRuleEngine.evaluateRequest(
                "https://media.site.com/banner.png",
                "foo.com",
                ShieldRuleEngine.ResourceType.IMAGE
            ).blocked
        )
        assertFalse(
            ShieldRuleEngine.evaluateRequest(
                "https://media.site.com/index.html",
                "foo.com",
                ShieldRuleEngine.ResourceType.DOCUMENT
            ).blocked
        )
    }

    @Test
    fun badfilterCancelsMatchingBlockRuleInsteadOfBlocking() {
        ShieldRuleEngine.loadFromLines(
            listOf(
                "||broken-fp.example.com^",
                "||broken-fp.example.com^\$badfilter"
            )
        )

        assertFalse(ShieldRuleEngine.evaluateRequest("https://broken-fp.example.com/main.js", "app.com").blocked)
    }

    @Test
    fun exceptionsAndImportantPrecedenceWorkCorrectly() {
        ShieldRuleEngine.loadFromLines(
            listOf(
                "||adnetwork.io^",
                "@@||safe.adnetwork.io^",
                "||malware.bad.org^\$important",
                "@@||malware.bad.org^"
            )
        )

        assertTrue(ShieldRuleEngine.evaluateRequest("https://x.adnetwork.io/a.js", "site.com").blocked)
        assertFalse(ShieldRuleEngine.evaluateRequest("https://safe.adnetwork.io/sdk.js", "site.com").blocked)
        // $important overrides normal @@ exception
        assertTrue(ShieldRuleEngine.evaluateRequest("https://malware.bad.org/evil.js", "site.com").blocked)
    }

    @Test
    fun userWhitelistBypassesBlocksAndCosmeticRules() {
        ShieldRuleEngine.loadFromLines(
            listOf(
                "||ads.partner.com^",
                "example.com##.banner-ad"
            )
        )

        assertFalse(
            ShieldRuleEngine.evaluateRequest(
                url = "https://ads.partner.com/s.js",
                pageHost = "example.com",
                whitelistedHosts = setOf("example.com")
            ).blocked
        )
        assertNull(
            ShieldRuleEngine.getCosmeticCssForHost("example.com", whitelistedHosts = setOf("example.com"))
        )
    }

    @Test
    fun cosmeticRulesGenerateSanitizedDomainCssAndRespectExceptions() {
        ShieldRuleEngine.loadFromLines(
            listOf(
                "##.global-ad-box",
                "news.org##.sidebar-promo",
                "news.org##.kept-banner",
                "news.org#@#.kept-banner",
                "news.org##.evil{background:url(x)}", // unsafe CSS rejected
                "news.org##div:has-text(Sponsored)"  // procedural uBO selector skipped
            )
        )

        val css = ShieldRuleEngine.getCosmeticCssForHost("www.news.org")
        assertNotNull(css)
        assertTrue(css!!.contains(".sidebar-promo"))
        assertTrue(css.contains(".global-ad-box"))
        assertFalse(css.contains(".kept-banner"))
        assertFalse(css.contains("evil"))
        assertFalse(css.contains("has-text"))
    }

    @Test
    fun supportsHostsFileAndGeneralPathRules() {
        ShieldRuleEngine.loadFromLines(
            listOf(
                "0.0.0.0 telemetry.example.net",
                "/pagead/js/adsbygoogle"
            )
        )

        assertTrue(ShieldRuleEngine.evaluateRequest("https://telemetry.example.net/ping", "app.io").blocked)
        assertTrue(ShieldRuleEngine.evaluateRequest("https://site.com/pagead/js/adsbygoogle.js", "site.com").blocked)
        assertEquals(2, ShieldRuleEngine.getRuleCount())
    }

    @Test
    fun handlesSubdomainWildcardsAndLargeFilterListWithoutRegexOom() {
        val bulk = ArrayList<String>(10_005)
        for (i in 0 until 5_000) {
            bulk.add("||ad$i.tracker.example^")
            bulk.add("||cdn$i.ads.org/banner*v$i^")
        }
        bulk.add("||track.io/px*end|")

        ShieldRuleEngine.loadFromLines(bulk)
        assertTrue(ShieldRuleEngine.getRuleCount() >= 10_000)
        assertTrue(ShieldRuleEngine.evaluateRequest("https://sub.cdn42.ads.org/banner_top_v42?x=1", "news.com").blocked)
        assertFalse(ShieldRuleEngine.evaluateRequest("https://sub.cdn42.ads.org/banner_top_v420", "news.com").blocked)
        assertTrue(ShieldRuleEngine.evaluateRequest("https://sub.track.io/px123end", "news.com").blocked)
        assertFalse(ShieldRuleEngine.evaluateRequest("https://sub.track.io/px123endmore", "news.com").blocked)
    }
}
