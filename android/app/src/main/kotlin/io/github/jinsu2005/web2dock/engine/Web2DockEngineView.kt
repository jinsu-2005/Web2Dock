package io.github.jinsu2005.web2dock.engine

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlertDialog
import android.app.Dialog
import android.app.DownloadManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.net.http.SslError
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.provider.MediaStore
import android.util.Base64
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.DownloadListener
import android.webkit.GeolocationPermissions
import android.webkit.JavascriptInterface
import android.webkit.JsPromptResult
import android.webkit.JsResult
import android.webkit.PermissionRequest
import android.webkit.RenderProcessGoneDetail
import android.webkit.SslErrorHandler
import android.webkit.URLUtil
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.browser.customtabs.CustomTabsIntent
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import io.github.jinsu2005.web2dock.BuildConfig
import io.github.jinsu2005.web2dock.MainActivity
import io.github.jinsu2005.web2dock.security.UrlPolicy
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileOutputStream
import java.util.Collections
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger

@SuppressLint("SetJavaScriptEnabled")
class Web2DockEngineView(
    private val activity: MainActivity,
    private val context: Context,
    viewId: Int,
    creationParams: Map<String?, Any?>?,
    messenger: BinaryMessenger
) : PlatformView, MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "Web2DockEngine"
        private const val MAX_BLOCKED_LOG = 100
        private val TRANSPARENT_GIF = byteArrayOf(
            0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00, 0x80.toByte(), 0x00, 0x00,
            0x00, 0x00, 0x00, 0xFF.toByte(), 0xFF.toByte(), 0xFF.toByte(), 0x21, 0xF9.toByte(), 0x04,
            0x01, 0x00, 0x00, 0x00, 0x00, 0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00,
            0x00, 0x02, 0x02, 0x44, 0x01, 0x00, 0x3B
        )
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val webView: WebView = WebView(activity)
    private val methodChannel: MethodChannel =
        MethodChannel(messenger, "io.github.jinsu2005.web2dock/engine_$viewId")

    private val profileId: String = creationParams?.get("profileId") as? String ?: "default"
    private val isIncognito: Boolean = creationParams?.get("isIncognito") as? Boolean ?: false
    private val defaultWebViewUa: String = WebSettings.getDefaultUserAgent(activity)
    private val cleanMobileUa: String = UrlPolicy.buildCleanMobileUserAgent(defaultWebViewUa)
    private val dynamicDesktopUa: String = UrlPolicy.buildDesktopUserAgent(defaultWebViewUa)

    // Dynamic configuration (updated in-place without destroying WebView)
    @Volatile private var shieldEnabled: Boolean = true
    @Volatile private var desktopMode: Boolean = false
    @Volatile private var jsEnabled: Boolean = true
    @Volatile private var cookiesEnabled: Boolean = true
    @Volatile private var thirdPartyCookiesEnabled: Boolean = true
    @Volatile private var forceDarkMode: Boolean = false
    @Volatile private var popupBlockingEnabled: Boolean = true
    @Volatile private var customUserAgent: String = ""
    @Volatile private var userAgentMode: String = "defaultAgent"
    @Volatile private var pinchToZoomEnabled: Boolean = true
    @Volatile private var openLinksExternally: Boolean = false
    @Volatile private var loadImagesEnabled: Boolean = true
    @Volatile private var backgroundPlaybackEnabled: Boolean = false
    @Volatile private var httpsOnlyEnabled: Boolean = true
    @Volatile private var textZoom: Int = 100

    // Runtime navigation & Shield telemetry
    @Volatile private var appOriginHost: String? = null
    @Volatile private var currentPageHost: String? = null
    @Volatile private var currentUrl: String = ""
    @Volatile private var lastMainPageLoadMs: Long = System.currentTimeMillis()
    private val blockedCount = AtomicInteger(0)
    private val whitelistedHosts = ConcurrentHashMap.newKeySet<String>()
    private val httpExemptHosts = ConcurrentHashMap.newKeySet<String>()
    private val blockedLogLock = Any()
    private val blockedLog = ArrayDeque<Map<String, Any>>()

    // Fullscreen & popup state (cleaned up on exit/dispose)
    private var customView: View? = null
    private var customViewCallback: WebChromeClient.CustomViewCallback? = null
    private var activePopupDialog: Dialog? = null
    private var disposed = false

    init {
        if (BuildConfig.DEBUG) {
            WebView.setWebContentsDebuggingEnabled(true)
        }

        // Bind isolated WebKit Multi-Profile before touching cookies/settings
        ProfileManager.bindProfile(webView, profileId)

        // Read initial creation params
        shieldEnabled = creationParams?.get("shieldEnabled") as? Boolean ?: true
        desktopMode = creationParams?.get("desktopMode") as? Boolean ?: false
        jsEnabled = creationParams?.get("jsEnabled") as? Boolean ?: true
        cookiesEnabled = creationParams?.get("cookiesEnabled") as? Boolean ?: true
        thirdPartyCookiesEnabled = creationParams?.get("thirdPartyCookiesEnabled") as? Boolean ?: true
        val hwAccelEnabled = creationParams?.get("hardwareAccelerationEnabled") as? Boolean ?: true
        forceDarkMode = creationParams?.get("forceDarkMode") as? Boolean ?: false
        popupBlockingEnabled = creationParams?.get("popupBlockingEnabled") as? Boolean ?: true
        customUserAgent = creationParams?.get("customUserAgent") as? String ?: ""
        userAgentMode = creationParams?.get("userAgentMode") as? String ?: "defaultAgent"
        pinchToZoomEnabled = creationParams?.get("pinchToZoomEnabled") as? Boolean ?: true
        openLinksExternally = creationParams?.get("openLinksExternally") as? Boolean ?: false
        loadImagesEnabled = creationParams?.get("loadImagesEnabled") as? Boolean ?: true
        backgroundPlaybackEnabled = creationParams?.get("backgroundPlaybackEnabled") as? Boolean ?: false
        httpsOnlyEnabled = creationParams?.get("httpsOnlyEnabled") as? Boolean ?: true
        textZoom = (creationParams?.get("textZoom") as? Number)?.toInt()?.coerceIn(50, 200) ?: 100

        @Suppress("UNCHECKED_CAST")
        val initialWhitelist = creationParams?.get("whitelistedHosts") as? List<String>
        if (initialWhitelist != null) {
            initialWhitelist.map { it.lowercase().trim() }.filter { it.isNotEmpty() }.forEach {
                whitelistedHosts.add(it)
            }
        }

        webView.setLayerType(
            if (hwAccelEnabled) View.LAYER_TYPE_HARDWARE else View.LAYER_TYPE_SOFTWARE,
            null
        )
        webView.setBackgroundColor(Color.BLACK)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            webView.importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES
            // Give Chromium renderer top foreground scheduling priority while visible
            webView.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, true)
        }

        activity.setActiveEngineView(this)
        applyWebSettings()
        applyCookieSettings()

        // Safe scoped JS bridge exclusively for blob: download saving
        webView.addJavascriptInterface(BlobDownloadBridge(), "__web2dockDownload")

        webView.setFindListener { activeMatchOrdinal, numberOfMatches, isDoneCounting ->
            if (isDoneCounting) {
                emitToFlutter(
                    "onFindResult",
                    mapOf("activeMatch" to activeMatchOrdinal, "totalMatches" to numberOfMatches)
                )
            }
        }

        webView.webViewClient = createWebViewClient()
        webView.webChromeClient = createWebChromeClient()
        webView.setDownloadListener(createDownloadListener())

        methodChannel.setMethodCallHandler(this)

        val initialUrl = creationParams?.get("initialUrl") as? String
        if (!initialUrl.isNullOrBlank()) {
            appOriginHost = UrlPolicy.extractHost(initialUrl)
            currentPageHost = appOriginHost
            activity.preResolveHost(appOriginHost)
            val targetUrl = UrlPolicy.upgradeToHttpsIfNeeded(initialUrl, httpsOnlyEnabled, httpExemptHosts)
                ?: initialUrl
            currentUrl = targetUrl
            webView.loadUrl(targetUrl)
        }
    }

    // ── Settings Application ──────────────────────────────────────────────────

    private fun resolveUserAgent(): String {
        return when {
            customUserAgent.isNotBlank() -> customUserAgent
            desktopMode || userAgentMode == "desktop" -> dynamicDesktopUa
            else -> cleanMobileUa
        }
    }

    private fun applyWebSettings() {
        webView.settings.apply {
            javaScriptEnabled = jsEnabled
            javaScriptCanOpenWindowsAutomatically = !popupBlockingEnabled
            domStorageEnabled = true
            mediaPlaybackRequiresUserGesture = false
            setSupportMultipleWindows(true)
            allowFileAccess = false
            allowContentAccess = true
            cacheMode = WebSettings.LOAD_DEFAULT
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE

            // Zoom & viewport
            setSupportZoom(pinchToZoomEnabled)
            builtInZoomControls = pinchToZoomEnabled
            displayZoomControls = false
            this.textZoom = this@Web2DockEngineView.textZoom

            val useDesktopLayout = desktopMode || userAgentMode == "desktop"
            useWideViewPort = useDesktopLayout
            loadWithOverviewMode = useDesktopLayout

            loadsImagesAutomatically = loadImagesEnabled
            userAgentString = resolveUserAgent()

            if (WebViewFeature.isFeatureSupported(WebViewFeature.ALGORITHMIC_DARKENING)) {
                try {
                    WebSettingsCompat.setAlgorithmicDarkeningAllowed(this, forceDarkMode)
                } catch (_: Exception) {}
            }

            if (WebViewFeature.isFeatureSupported(WebViewFeature.SAFE_BROWSING_ENABLE)) {
                try {
                    WebSettingsCompat.setSafeBrowsingEnabled(this, true)
                } catch (_: Exception) {}
            }

            if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_AUTHENTICATION)) {
                try {
                    WebSettingsCompat.setWebAuthenticationSupport(
                        this,
                        WebSettingsCompat.WEB_AUTHENTICATION_SUPPORT_FOR_APP
                    )
                } catch (_: Exception) {}
            }
        }
    }

    private fun applyCookieSettings() {
        val cm: CookieManager = ProfileManager.getCookieManager(profileId)
        cm.setAcceptCookie(cookiesEnabled)
        cm.setAcceptThirdPartyCookies(webView, cookiesEnabled && thirdPartyCookiesEnabled)
    }

    // ── WebViewClient ─────────────────────────────────────────────────────────

    private fun createWebViewClient(): WebViewClient = object : WebViewClient() {

        override fun onRenderProcessGone(view: WebView?, detail: RenderProcessGoneDetail?): Boolean {
            Log.e(TAG, "WebView render process gone (didCrash=${detail?.didCrash()})")
            emitToFlutter("onRenderProcessGone", mapOf("didCrash" to (detail?.didCrash() ?: true)))
            return true
        }

        override fun shouldInterceptRequest(
            view: WebView?,
            request: WebResourceRequest?
        ): WebResourceResponse? {
            if (!shieldEnabled || request == null) {
                return super.shouldInterceptRequest(view, request)
            }
            val url = request.url?.toString() ?: return super.shouldInterceptRequest(view, request)
            val resourceType = ShieldRuleEngine.inferResourceType(
                url = url,
                isForMainFrame = request.isForMainFrame,
                headers = request.requestHeaders
            )
            val decision = ShieldRuleEngine.evaluateRequest(
                url = url,
                pageHost = currentPageHost,
                resourceType = resourceType,
                whitelistedHosts = whitelistedHosts
            )
            if (decision.blocked) {
                recordBlocked(url, decision.reason ?: "Blocked", resourceType.name)
                if (request.isForMainFrame) {
                    emitToFlutter(
                        "onBlockedMainFrame",
                        mapOf(
                            "url" to url,
                            "host" to (UrlPolicy.extractHost(url) ?: ""),
                            "reason" to (decision.reason ?: "Blocked by Shield")
                        )
                    )
                    return WebResourceResponse("text/plain", "UTF-8", 204, "No Content", null, ByteArrayInputStream(ByteArray(0)))
                }
                return buildEmptyResponseForType(resourceType)
            }
            return super.shouldInterceptRequest(view, request)
        }

        override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
            val url = request?.url?.toString() ?: return false
            val hasGesture = request.hasGesture()
            val isMainFrame = request.isForMainFrame
            return handleNavigation(view, url, hasGesture, isMainFrame)
        }

        override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
            super.onPageStarted(view, url, favicon)
            lastMainPageLoadMs = System.currentTimeMillis()
            if (!url.isNullOrBlank()) {
                currentUrl = url
                UrlPolicy.extractHost(url)?.let { currentPageHost = it }
            }
            emitHistory(view)
            emitToFlutter("onPageStarted", mapOf("url" to (url ?: "")))
        }

        override fun onPageFinished(view: WebView?, url: String?) {
            super.onPageFinished(view, url)
            if (!url.isNullOrBlank()) {
                currentUrl = url
                UrlPolicy.extractHost(url)?.let { currentPageHost = it }
            }
            emitHistory(view)
            emitToFlutter("onPageFinished", mapOf("url" to (url ?: "")))
            injectCosmeticCssIfNeeded(view, currentPageHost)
        }

        override fun doUpdateVisitedHistory(view: WebView?, url: String?, isReload: Boolean) {
            super.doUpdateVisitedHistory(view, url, isReload)
            if (!url.isNullOrBlank()) {
                currentUrl = url
                UrlPolicy.extractHost(url)?.let { currentPageHost = it }
            }
            emitHistory(view)
        }

        override fun onReceivedError(
            view: WebView?,
            request: WebResourceRequest?,
            error: WebResourceError?
        ) {
            super.onReceivedError(view, request, error)
            if (request?.isForMainFrame == true) {
                emitToFlutter(
                    "onLoadError",
                    mapOf(
                        "url" to (request.url?.toString() ?: currentUrl),
                        "errorCode" to (error?.errorCode ?: -1),
                        "description" to (error?.description?.toString() ?: "Failed to load page")
                    )
                )
            }
        }

        override fun onReceivedHttpError(
            view: WebView?,
            request: WebResourceRequest?,
            errorResponse: WebResourceResponse?
        ) {
            super.onReceivedHttpError(view, request, errorResponse)
            val status = errorResponse?.statusCode ?: 0
            if (request?.isForMainFrame == true && status >= 400) {
                emitToFlutter(
                    "onHttpError",
                    mapOf(
                        "url" to (request.url?.toString() ?: currentUrl),
                        "statusCode" to status,
                        "reason" to (errorResponse?.reasonPhrase ?: "HTTP Error $status")
                    )
                )
            }
        }

        override fun onReceivedSslError(
            view: WebView?,
            handler: SslErrorHandler?,
            error: SslError?
        ) {
            // Security-first default: never auto-proceed on invalid certificates
            handler?.cancel()
            val failingUrl = error?.url ?: currentUrl
            val primaryError = when (error?.primaryError) {
                SslError.SSL_EXPIRED -> "Certificate has expired"
                SslError.SSL_IDMISMATCH -> "Certificate hostname mismatch"
                SslError.SSL_NOTYETVALID -> "Certificate is not yet valid"
                SslError.SSL_UNTRUSTED -> "Certificate authority is not trusted"
                else -> "SSL handshake error"
            }
            emitToFlutter(
                "onSslError",
                mapOf(
                    "url" to failingUrl,
                    "host" to (UrlPolicy.extractHost(failingUrl) ?: ""),
                    "reason" to primaryError
                )
            )
        }
    }

    private fun handleNavigation(
        view: WebView?,
        url: String,
        hasGesture: Boolean,
        isMainFrame: Boolean
    ): Boolean {
        val kind = UrlPolicy.classifyUrl(url)
        when (kind) {
            UrlPolicy.UrlSchemeKind.INTERNAL_WEB -> return false
            UrlPolicy.UrlSchemeKind.BLOCKED -> {
                Log.w(TAG, "Blocked disallowed URL scheme: $url")
                return true
            }
            UrlPolicy.UrlSchemeKind.INTENT -> {
                if (!hasGesture && shieldEnabled) {
                    recordBlocked(url, "Blocked auto intent redirect", "POPUP")
                    return true
                }
                return handleSafeIntentUri(view, url)
            }
            UrlPolicy.UrlSchemeKind.EXTERNAL_APP -> {
                if (!hasGesture && shieldEnabled) {
                    recordBlocked(url, "Blocked auto external app redirect", "POPUP")
                    return true
                }
                return launchExternalUriSafely(url)
            }
            UrlPolicy.UrlSchemeKind.HTTP, UrlPolicy.UrlSchemeKind.HTTPS -> {
                val origin = appOriginHost ?: currentPageHost
                val isCrossSite = origin != null && !UrlPolicy.isSameSite(url, origin)

                // Shield navigation check (evaluate BOTH DOCUMENT and POPUP rules on cross-site redirects)
                if (shieldEnabled) {
                    val primaryType = if (isMainFrame) {
                        ShieldRuleEngine.ResourceType.DOCUMENT
                    } else {
                        ShieldRuleEngine.ResourceType.SUBDOCUMENT
                    }
                    var decision = ShieldRuleEngine.evaluateRequest(
                        url = url,
                        pageHost = currentPageHost,
                        resourceType = primaryType,
                        whitelistedHosts = whitelistedHosts
                    )
                    if (!decision.blocked && isMainFrame && isCrossSite) {
                        decision = ShieldRuleEngine.evaluateRequest(
                            url = url,
                            pageHost = currentPageHost,
                            resourceType = ShieldRuleEngine.ResourceType.POPUP,
                            whitelistedHosts = whitelistedHosts
                        )
                    }
                    if (decision.blocked) {
                        recordBlocked(url, decision.reason ?: "Blocked redirect", "DOCUMENT")
                        emitToFlutter(
                            "onBlockedRedirect",
                            mapOf(
                                "url" to url,
                                "host" to (UrlPolicy.extractHost(url) ?: ""),
                                "reason" to (decision.reason ?: "Blocked by Shield")
                            )
                        )
                        return true
                    }

                    // Block automatic (non-gesture) cross-site ad redirects after initial page load
                    val elapsedSinceLoad = System.currentTimeMillis() - lastMainPageLoadMs
                    if (popupBlockingEnabled &&
                        isMainFrame &&
                        !hasGesture &&
                        isCrossSite &&
                        elapsedSinceLoad > 4000L &&
                        !isHostWhitelisted(url) &&
                        !isLikelyAuthOrPaymentUrl(url)
                    ) {
                        recordBlocked(url, "Blocked auto cross-site redirect", "POPUP")
                        emitToFlutter(
                            "onBlockedRedirect",
                            mapOf(
                                "url" to url,
                                "host" to (UrlPolicy.extractHost(url) ?: ""),
                                "reason" to "Blocked automatic redirect"
                            )
                        )
                        return true
                    }
                }

                // HTTPS-Only automatic upgrade (for main-frame HTTP navigations)
                if (isMainFrame && kind == UrlPolicy.UrlSchemeKind.HTTP) {
                    val upgraded = UrlPolicy.upgradeToHttpsIfNeeded(url, httpsOnlyEnabled, httpExemptHosts)
                    if (upgraded != null) {
                        view?.loadUrl(upgraded)
                        return true
                    }
                }

                // Open external-domain links in external browser (ONLY when cross-site, never same-site!)
                if (openLinksExternally && isMainFrame && isCrossSite) {
                    if (!hasGesture && shieldEnabled) {
                        recordBlocked(url, "Blocked background cross-site redirect", "POPUP")
                        return true
                    }
                    return openInCustomTabOrBrowser(url)
                }

                return false
            }
        }
    }

    /**
     * Safely handles `intent://` links following Android Intent security guidelines:
     * strips component, selector, and URI permission grant flags, blocks targeting our own
     * app components, enforces CATEGORY_BROWSABLE, and honors `browser_fallback_url`.
     */
    private fun handleSafeIntentUri(view: WebView?, rawUrl: String): Boolean {
        return try {
            val intent = Intent.parseUri(rawUrl, Intent.URI_INTENT_SCHEME).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
                component = null
                selector = null
                flags = flags and (
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                    ).inv()
            }

            val pm = activity.packageManager
            val resolved = intent.resolveActivity(pm)
            if (resolved != null && resolved.packageName != activity.packageName) {
                activity.startActivity(intent)
                true
            } else {
                val fallback = intent.getStringExtra("browser_fallback_url")
                if (!fallback.isNullOrBlank()) {
                    val fallbackKind = UrlPolicy.classifyUrl(fallback)
                    if (fallbackKind == UrlPolicy.UrlSchemeKind.HTTP || fallbackKind == UrlPolicy.UrlSchemeKind.HTTPS) {
                        view?.loadUrl(fallback)
                    }
                }
                true
            }
        } catch (e: Exception) {
            Log.w(TAG, "Rejected malformed intent URI: ${e.message}")
            true
        }
    }

    private fun launchExternalUriSafely(url: String): Boolean {
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
            }
            val resolved = intent.resolveActivity(activity.packageManager)
            if (resolved != null && resolved.packageName != activity.packageName) {
                activity.startActivity(intent)
            }
            true
        } catch (_: Exception) {
            true
        }
    }

    private fun openInCustomTabOrBrowser(url: String): Boolean {
        return try {
            val customTabsIntent = CustomTabsIntent.Builder()
                .setShowTitle(true)
                .build()
            customTabsIntent.launchUrl(activity, Uri.parse(url))
            true
        } catch (_: Exception) {
            launchExternalUriSafely(url)
        }
    }

    // ── WebChromeClient ───────────────────────────────────────────────────────

    private fun createWebChromeClient(): WebChromeClient = object : WebChromeClient() {

        override fun onProgressChanged(view: WebView?, newProgress: Int) {
            super.onProgressChanged(view, newProgress)
            emitToFlutter("onProgressChanged", mapOf("progress" to newProgress))
        }

        override fun onReceivedTitle(view: WebView?, title: String?) {
            super.onReceivedTitle(view, title)
            if (!title.isNullOrBlank()) {
                emitToFlutter("onTitleChanged", mapOf("title" to title))
            }
        }

        override fun onCreateWindow(
            view: WebView?,
            isDialog: Boolean,
            isUserGesture: Boolean,
            resultMsg: Message?
        ): Boolean {
            // Kill background pop-unders when Shield or Popup Blocking is active
            if ((popupBlockingEnabled || shieldEnabled) && !isUserGesture) {
                recordBlocked(currentUrl, "Blocked automatic pop-up window", "POPUP")
                return false
            }

            val transport = resultMsg?.obj as? WebView.WebViewTransport ?: return false
            openManagedPopupWindow(transport, resultMsg)
            return true
        }

        override fun onShowFileChooser(
            webView: WebView?,
            filePathCallback: ValueCallback<Array<Uri>>?,
            fileChooserParams: FileChooserParams?
        ): Boolean {
            if (filePathCallback == null) return false
            return activity.launchFileChooser(filePathCallback, fileChooserParams)
        }

        override fun onShowCustomView(view: View?, callback: CustomViewCallback?) {
            if (customView != null) {
                callback?.onCustomViewHidden()
                return
            }
            val decorView = activity.window.decorView as? FrameLayout ?: run {
                callback?.onCustomViewHidden()
                return
            }
            view?.let {
                decorView.addView(
                    it,
                    FrameLayout.LayoutParams(
                        FrameLayout.LayoutParams.MATCH_PARENT,
                        FrameLayout.LayoutParams.MATCH_PARENT
                    )
                )
            }
            activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            hideSystemBars()
            customView = view
            customViewCallback = callback
            activity.setVideoFullscreenActive(true)
            emitToFlutter("onEnterFullscreen", null)
        }

        override fun onHideCustomView() {
            exitFullscreenInternal()
        }

        override fun onJsAlert(
            view: WebView?,
            url: String?,
            message: String?,
            result: JsResult?
        ): Boolean {
            if (activity.isFinishing || activity.isDestroyed) {
                result?.cancel()
                return true
            }
            AlertDialog.Builder(activity)
                .setTitle(UrlPolicy.extractHost(url) ?: "Notice")
                .setMessage(message ?: "")
                .setPositiveButton(android.R.string.ok) { _, _ -> result?.confirm() }
                .setOnCancelListener { result?.cancel() }
                .show()
            return true
        }

        override fun onJsConfirm(
            view: WebView?,
            url: String?,
            message: String?,
            result: JsResult?
        ): Boolean {
            if (activity.isFinishing || activity.isDestroyed) {
                result?.cancel()
                return true
            }
            AlertDialog.Builder(activity)
                .setTitle(UrlPolicy.extractHost(url) ?: "Confirm")
                .setMessage(message ?: "")
                .setPositiveButton(android.R.string.ok) { _, _ -> result?.confirm() }
                .setNegativeButton(android.R.string.cancel) { _, _ -> result?.cancel() }
                .setOnCancelListener { result?.cancel() }
                .show()
            return true
        }

        override fun onJsPrompt(
            view: WebView?,
            url: String?,
            message: String?,
            defaultValue: String?,
            result: JsPromptResult?
        ): Boolean {
            if (activity.isFinishing || activity.isDestroyed) {
                result?.cancel()
                return true
            }
            val input = EditText(activity).apply { setText(defaultValue ?: "") }
            AlertDialog.Builder(activity)
                .setTitle(UrlPolicy.extractHost(url) ?: "Prompt")
                .setMessage(message ?: "")
                .setView(input)
                .setPositiveButton(android.R.string.ok) { _, _ ->
                    result?.confirm(input.text?.toString() ?: "")
                }
                .setNegativeButton(android.R.string.cancel) { _, _ -> result?.cancel() }
                .setOnCancelListener { result?.cancel() }
                .show()
            return true
        }

        override fun onPermissionRequest(request: PermissionRequest?) {
            if (request == null) return
            val origin = request.origin?.toString() ?: ""
            val resources = request.resources.toList()
            mainHandler.post {
                methodChannel.invokeMethod(
                    "onPermissionRequest",
                    mapOf("origin" to origin, "resources" to resources),
                    object : MethodChannel.Result {
                        override fun success(result: Any?) {
                            if (result != true) {
                                request.deny()
                                return
                            }
                            val osPerms = ArrayList<String>()
                            if (resources.contains(PermissionRequest.RESOURCE_VIDEO_CAPTURE)) {
                                osPerms.add(Manifest.permission.CAMERA)
                            }
                            if (resources.contains(PermissionRequest.RESOURCE_AUDIO_CAPTURE)) {
                                osPerms.add(Manifest.permission.RECORD_AUDIO)
                            }
                            if (osPerms.isEmpty()) {
                                request.grant(request.resources)
                            } else {
                                activity.requestRuntimePermissionsDetailed(osPerms) { outcome ->
                                    val grantedResources = ArrayList<String>()
                                    for (res in resources) {
                                        when (res) {
                                            PermissionRequest.RESOURCE_VIDEO_CAPTURE -> {
                                                if (outcome.grants[Manifest.permission.CAMERA] == true) {
                                                    grantedResources.add(res)
                                                }
                                            }
                                            PermissionRequest.RESOURCE_AUDIO_CAPTURE -> {
                                                if (outcome.grants[Manifest.permission.RECORD_AUDIO] == true) {
                                                    grantedResources.add(res)
                                                }
                                            }
                                            else -> grantedResources.add(res)
                                        }
                                    }
                                    if (grantedResources.isNotEmpty()) {
                                        request.grant(grantedResources.toTypedArray())
                                    } else {
                                        request.deny()
                                    }
                                    if (outcome.permanentlyDenied.isNotEmpty()) {
                                        val label = outcome.permanentlyDenied.joinToString(" & ") {
                                            when (it) {
                                                Manifest.permission.CAMERA -> "Camera"
                                                Manifest.permission.RECORD_AUDIO -> "Microphone"
                                                else -> it
                                            }
                                        }
                                        emitToFlutter(
                                            "onPermissionBlockedInOs",
                                            mapOf("permission" to label, "origin" to origin)
                                        )
                                    }
                                }
                            }
                        }

                        override fun error(code: String, msg: String?, details: Any?) = request.deny()
                        override fun notImplemented() = request.deny()
                    }
                )
            }
        }

        override fun onGeolocationPermissionsShowPrompt(
            origin: String?,
            callback: GeolocationPermissions.Callback?
        ) {
            if (origin == null || callback == null) return
            mainHandler.post {
                methodChannel.invokeMethod(
                    "onGeolocationPermission",
                    mapOf("origin" to origin),
                    object : MethodChannel.Result {
                        override fun success(result: Any?) {
                            if (result != true) {
                                callback.invoke(origin, false, false)
                                return
                            }
                            activity.requestRuntimePermissionsDetailed(
                                listOf(
                                    Manifest.permission.ACCESS_FINE_LOCATION,
                                    Manifest.permission.ACCESS_COARSE_LOCATION
                                )
                            ) { outcome ->
                                // Grant if EITHER Precise (FINE) OR Approximate (COARSE) Location is allowed
                                val locationGranted =
                                    outcome.grants[Manifest.permission.ACCESS_FINE_LOCATION] == true ||
                                        outcome.grants[Manifest.permission.ACCESS_COARSE_LOCATION] == true
                                callback.invoke(origin, locationGranted, false)
                                if (!locationGranted && outcome.permanentlyDenied.isNotEmpty()) {
                                    emitToFlutter(
                                        "onPermissionBlockedInOs",
                                        mapOf("permission" to "Location", "origin" to origin)
                                    )
                                }
                            }
                        }

                        override fun error(code: String, msg: String?, details: Any?) =
                            callback.invoke(origin, false, false)

                        override fun notImplemented() =
                            callback.invoke(origin, false, false)
                    }
                )
            }
        }
    }

    private fun isHostWhitelisted(url: String): Boolean {
        val host = UrlPolicy.extractHost(url)?.lowercase() ?: return false
        for (wl in whitelistedHosts) {
            val clean = wl.trim().lowercase()
            if (clean.isNotEmpty() && (host == clean || host.endsWith(".$clean"))) {
                return true
            }
        }
        return false
    }

    private fun isLikelyAuthOrPaymentUrl(url: String): Boolean {
        val host = UrlPolicy.extractHost(url)?.lowercase() ?: return false
        val lowerUrl = url.lowercase()
        val authDomains = listOf(
            "google.com", "googleapis.com", "gstatic.com", "apple.com", "github.com",
            "microsoftonline.com", "live.com", "discord.com", "facebook.com",
            "auth0.com", "okta.com", "anilist.co", "myanimelist.net", "simkl.com",
            "paypal.com", "stripe.com", "razorpay.com", "cloudflare.com",
            "hcaptcha.com", "recaptcha.net", "challenges.cloudflare.com"
        )
        if (authDomains.any { host == it || host.endsWith(".$it") }) return true
        return host.startsWith("auth.") ||
            host.startsWith("login.") ||
            host.startsWith("signin.") ||
            host.startsWith("sso.") ||
            host.startsWith("accounts.") ||
            lowerUrl.contains("/oauth") ||
            lowerUrl.contains("/login") ||
            lowerUrl.contains("/signin") ||
            lowerUrl.contains("/authorize")
    }

    /**
     * Opens a properly managed, leak-free in-app popup WebView dialog.
     * Defers displaying the dialog until the popup's actual target URL passes Shield
     * and pop-up redirect checks so click-jack ad popups are killed silently without
     * flashing over the user's screen, while legitimate OAuth/same-site popups work normally.
     */
    private fun openManagedPopupWindow(transport: WebView.WebViewTransport, resultMsg: Message) {
        dismissPopupDialog()

        val childWebView = WebView(activity)
        ProfileManager.bindProfile(childWebView, profileId)
        childWebView.settings.apply {
            javaScriptEnabled = jsEnabled
            domStorageEnabled = true
            setSupportMultipleWindows(false)
            allowFileAccess = false
            userAgentString = resolveUserAgent()
        }
        val cm = ProfileManager.getCookieManager(profileId)
        cm.setAcceptCookie(cookiesEnabled)
        cm.setAcceptThirdPartyCookies(childWebView, cookiesEnabled && thirdPartyCookiesEnabled)

        val dialog = Dialog(activity, android.R.style.Theme_Black_NoTitleBar_Fullscreen)
        val titleView = TextView(activity).apply {
            text = "Loading…"
            setTextColor(Color.WHITE)
            textSize = 14f
            maxLines = 1
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val closeBtn = ImageButton(activity).apply {
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setBackgroundColor(Color.TRANSPARENT)
            setColorFilter(Color.WHITE)
            contentDescription = "Close popup"
            setOnClickListener { dialog.dismiss() }
        }
        val header = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(Color.parseColor("#0F172A"))
            setPadding(36, 24, 24, 24)
            addView(titleView)
            addView(closeBtn)
        }
        val container = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            addView(header, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            addView(childWebView, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        }
        dialog.setContentView(container)

        var dialogShown = false
        var popupKilled = false

        fun destroyChildWebView() {
            try {
                childWebView.stopLoading()
                childWebView.webViewClient = WebViewClient()
                childWebView.webChromeClient = null
                (childWebView.parent as? ViewGroup)?.removeView(childWebView)
                childWebView.destroy()
            } catch (_: Exception) {}
        }

        fun killPopupQuietly() {
            if (popupKilled) return
            popupKilled = true
            if (dialogShown) {
                try {
                    dialog.dismiss()
                } catch (_: Exception) {}
            } else {
                destroyChildWebView()
            }
        }

        fun checkAndMaybeBlockPopupUrl(url: String): Boolean {
            if (popupKilled) return true
            if (url.isBlank() || url.equals("about:blank", ignoreCase = true)) return false

            val kind = UrlPolicy.classifyUrl(url)
            if (kind == UrlPolicy.UrlSchemeKind.BLOCKED) {
                killPopupQuietly()
                return true
            }

            if (shieldEnabled && (kind == UrlPolicy.UrlSchemeKind.HTTP || kind == UrlPolicy.UrlSchemeKind.HTTPS)) {
                var decision = ShieldRuleEngine.evaluateRequest(
                    url,
                    currentPageHost,
                    ShieldRuleEngine.ResourceType.POPUP,
                    whitelistedHosts
                )
                if (!decision.blocked) {
                    decision = ShieldRuleEngine.evaluateRequest(
                        url,
                        currentPageHost,
                        ShieldRuleEngine.ResourceType.DOCUMENT,
                        whitelistedHosts
                    )
                }
                if (decision.blocked) {
                    recordBlocked(url, decision.reason ?: "Blocked popup ad", "POPUP")
                    emitToFlutter(
                        "onBlockedRedirect",
                        mapOf(
                            "url" to url,
                            "host" to (UrlPolicy.extractHost(url) ?: ""),
                            "reason" to (decision.reason ?: "Blocked popup ad")
                        )
                    )
                    killPopupQuietly()
                    return true
                }

                // When Popup Blocking is ON, block cross-site click-jack ad popups that aren't
                // same-site, whitelisted, or OAuth/login/payment flows, with 1-tap [Allow] toast.
                val origin = appOriginHost ?: currentPageHost
                val isCrossSite = origin != null && !UrlPolicy.isSameSite(url, origin)
                if (popupBlockingEnabled &&
                    isCrossSite &&
                    !isHostWhitelisted(url) &&
                    !isLikelyAuthOrPaymentUrl(url)
                ) {
                    recordBlocked(url, "Blocked pop-up redirect", "POPUP")
                    emitToFlutter(
                        "onBlockedRedirect",
                        mapOf(
                            "url" to url,
                            "host" to (UrlPolicy.extractHost(url) ?: ""),
                            "reason" to "Blocked pop-up redirect"
                        )
                    )
                    killPopupQuietly()
                    return true
                }
            }

            if (!dialogShown && !popupKilled && !activity.isFinishing && !activity.isDestroyed) {
                dialogShown = true
                activePopupDialog = dialog
                dialog.show()
            }
            return false
        }

        childWebView.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(
                v: WebView?,
                request: WebResourceRequest?
            ): WebResourceResponse? {
                if (!shieldEnabled || request == null) return super.shouldInterceptRequest(v, request)
                val url = request.url?.toString() ?: return super.shouldInterceptRequest(v, request)
                val type = ShieldRuleEngine.inferResourceType(url, request.isForMainFrame, request.requestHeaders)
                val decision = ShieldRuleEngine.evaluateRequest(url, currentPageHost, type, whitelistedHosts)
                if (decision.blocked) {
                    recordBlocked(url, decision.reason ?: "Blocked popup resource", type.name)
                    if (request.isForMainFrame) {
                        mainHandler.post { killPopupQuietly() }
                    }
                    return buildEmptyResponseForType(type)
                }
                return super.shouldInterceptRequest(v, request)
            }

            override fun shouldOverrideUrlLoading(v: WebView?, request: WebResourceRequest?): Boolean {
                val url = request?.url?.toString() ?: return false
                if (checkAndMaybeBlockPopupUrl(url)) return true
                val kind = UrlPolicy.classifyUrl(url)
                if (kind == UrlPolicy.UrlSchemeKind.INTENT) return handleSafeIntentUri(v, url)
                if (kind == UrlPolicy.UrlSchemeKind.EXTERNAL_APP) return launchExternalUriSafely(url)
                return false
            }

            override fun onPageStarted(v: WebView?, url: String?, favicon: Bitmap?) {
                super.onPageStarted(v, url, favicon)
                if (!url.isNullOrBlank() && checkAndMaybeBlockPopupUrl(url)) {
                    v?.stopLoading()
                    return
                }
                titleView.text = UrlPolicy.extractHost(url) ?: "Popup"
            }
        }

        childWebView.webChromeClient = object : WebChromeClient() {
            override fun onCloseWindow(window: WebView?) {
                killPopupQuietly()
            }

            override fun onReceivedTitle(v: WebView?, title: String?) {
                if (!title.isNullOrBlank()) titleView.text = title
            }
        }

        dialog.setOnDismissListener {
            popupKilled = true
            destroyChildWebView()
            if (activePopupDialog === dialog) activePopupDialog = null
        }

        // Prevent leaked invisible child WebViews if an ad script opens about:blank and stalls
        mainHandler.postDelayed({
            if (!dialogShown && !popupKilled) {
                killPopupQuietly()
            }
        }, 5000L)

        transport.webView = childWebView
        resultMsg.sendToTarget()
    }

    private fun dismissPopupDialog() {
        try {
            activePopupDialog?.dismiss()
        } catch (_: Exception) {}
        activePopupDialog = null
    }

    // ── Downloads (Authenticated HTTP + blob:) ────────────────────────────────

    private fun createDownloadListener(): DownloadListener =
        DownloadListener { url, userAgent, contentDisposition, mimetype, _ ->
            if (url.isNullOrBlank()) return@DownloadListener
            val filename = sanitizeFilename(URLUtil.guessFileName(url, contentDisposition, mimetype))
            val mime = mimetype?.ifBlank { "application/octet-stream" } ?: "application/octet-stream"

            if (url.startsWith("blob:", ignoreCase = true)) {
                val safeUrl = url.replace("\\", "\\\\").replace("'", "\\'")
                val safeName = filename.replace("\\", "\\\\").replace("'", "\\'")
                val safeMime = mime.replace("\\", "\\\\").replace("'", "\\'")
                val js = """
                    (function() {
                      fetch('$safeUrl')
                        .then(function(r) { return r.blob(); })
                        .then(function(blob) {
                          var reader = new FileReader();
                          reader.onloadend = function() {
                            if (window.__web2dockDownload) {
                              window.__web2dockDownload.saveBase64File(reader.result, '$safeMime', '$safeName');
                            }
                          };
                          reader.readAsDataURL(blob);
                        })
                        .catch(function() {});
                    })();
                """.trimIndent()
                webView.evaluateJavascript(js, null)
                return@DownloadListener
            }

            if (!url.startsWith("http://", ignoreCase = true) && !url.startsWith("https://", ignoreCase = true)) {
                Toast.makeText(activity, "Unsupported download link", Toast.LENGTH_SHORT).show()
                return@DownloadListener
            }

            try {
                val request = DownloadManager.Request(Uri.parse(url)).apply {
                    setMimeType(mime)
                    setTitle(filename)
                    setDescription("Downloading via Web2Dock")
                    setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                    setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, filename)
                    val cookies = ProfileManager.getCookieManager(profileId).getCookie(url)
                    if (!cookies.isNullOrEmpty()) {
                        addRequestHeader("Cookie", cookies)
                    }
                    val ua = userAgent?.ifBlank { resolveUserAgent() } ?: resolveUserAgent()
                    addRequestHeader("User-Agent", ua)
                    if (currentUrl.isNotBlank()) {
                        addRequestHeader("Referer", currentUrl)
                    }
                }
                val dm = activity.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                dm.enqueue(request)
                Toast.makeText(activity, "Downloading $filename…", Toast.LENGTH_SHORT).show()
            } catch (e: Exception) {
                Toast.makeText(activity, "Download failed: ${e.message}", Toast.LENGTH_SHORT).show()
            }
        }

    inner class BlobDownloadBridge {
        @JavascriptInterface
        fun saveBase64File(dataUrl: String?, mimeType: String?, filename: String?) {
            if (dataUrl.isNullOrBlank()) return
            val safeName = sanitizeFilename(filename ?: "download")
            val mime = mimeType?.ifBlank { "application/octet-stream" } ?: "application/octet-stream"
            activity.runOnBackground {
                try {
                    val base64Part = dataUrl.substringAfter("base64,", "")
                    if (base64Part.isEmpty()) return@runOnBackground
                    val bytes = Base64.decode(base64Part, Base64.DEFAULT)

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        val values = ContentValues().apply {
                            put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                            put(MediaStore.Downloads.MIME_TYPE, mime)
                            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                        }
                        val uri = activity.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                        if (uri != null) {
                            activity.contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                        }
                    } else {
                        @Suppress("DEPRECATION")
                        val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                        dir.mkdirs()
                        FileOutputStream(File(dir, safeName)).use { it.write(bytes) }
                    }
                    mainHandler.post {
                        Toast.makeText(activity, "Saved $safeName to Downloads", Toast.LENGTH_SHORT).show()
                    }
                } catch (e: Exception) {
                    mainHandler.post {
                        Toast.makeText(activity, "Blob save failed: ${e.message}", Toast.LENGTH_SHORT).show()
                    }
                }
            }
        }
    }

    private fun sanitizeFilename(raw: String): String {
        val cleaned = raw.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim()
        return cleaned.ifEmpty { "download_${System.currentTimeMillis()}" }.take(120)
    }

    // ── Cosmetic CSS & Helpers ────────────────────────────────────────────────

    private fun injectCosmeticCssIfNeeded(view: WebView?, host: String?) {
        if (!shieldEnabled || view == null || host.isNullOrBlank()) return
        val css = ShieldRuleEngine.getCosmeticCssForHost(host, whitelistedHosts) ?: return
        val escaped = css
            .replace("\\", "\\\\")
            .replace("'", "\\'")
            .replace("\n", "")
            .replace("\r", "")
        val script = """
            (function() {
              try {
                var id = '__web2dock_cosmetic';
                var el = document.getElementById(id);
                if (!el) {
                  el = document.createElement('style');
                  el.id = id;
                  (document.head || document.documentElement).appendChild(el);
                }
                el.textContent = '$escaped';
              } catch (e) {}
            })();
        """.trimIndent()
        view.evaluateJavascript(script, null)
    }

    private fun buildEmptyResponseForType(type: ShieldRuleEngine.ResourceType): WebResourceResponse {
        val corsHeaders = mapOf(
            "Access-Control-Allow-Origin" to "*",
            "Cache-Control" to "no-store"
        )
        return when (type) {
            ShieldRuleEngine.ResourceType.SCRIPT -> WebResourceResponse(
                "application/javascript", "UTF-8", 200, "OK", corsHeaders,
                ByteArrayInputStream("/* blocked by Web2Dock Shield */".toByteArray())
            )
            ShieldRuleEngine.ResourceType.STYLESHEET -> WebResourceResponse(
                "text/css", "UTF-8", 200, "OK", corsHeaders,
                ByteArrayInputStream(ByteArray(0))
            )
            ShieldRuleEngine.ResourceType.IMAGE -> WebResourceResponse(
                "image/gif", "UTF-8", 200, "OK", corsHeaders,
                ByteArrayInputStream(TRANSPARENT_GIF)
            )
            ShieldRuleEngine.ResourceType.XHR -> WebResourceResponse(
                "application/json", "UTF-8", 200, "OK", corsHeaders,
                ByteArrayInputStream("{}".toByteArray())
            )
            else -> WebResourceResponse(
                "text/plain", "UTF-8", 204, "No Content", corsHeaders,
                ByteArrayInputStream(ByteArray(0))
            )
        }
    }

    private fun recordBlocked(url: String, reason: String, resourceType: String) {
        val count = blockedCount.incrementAndGet()
        val host = UrlPolicy.extractHost(url) ?: ""
        synchronized(blockedLogLock) {
            if (blockedLog.size >= MAX_BLOCKED_LOG) blockedLog.removeLast()
            blockedLog.addFirst(
                mapOf(
                    "url" to url.take(300),
                    "host" to host,
                    "reason" to reason,
                    "resourceType" to resourceType,
                    "timestamp" to System.currentTimeMillis()
                )
            )
        }
        emitToFlutter("onResourceBlocked", mapOf("blockedCount" to count))
    }

    private fun emitHistory(view: WebView?) {
        if (view == null) return
        emitToFlutter(
            "onHistoryChanged",
            mapOf("canGoBack" to view.canGoBack(), "canGoForward" to view.canGoForward())
        )
    }

    private fun emitToFlutter(method: String, arguments: Any?) {
        if (disposed) return
        mainHandler.post {
            if (!disposed) {
                try {
                    methodChannel.invokeMethod(method, arguments)
                } catch (_: Exception) {}
            }
        }
    }

    private fun hideSystemBars() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val controller = activity.window.insetsController
            controller?.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
            controller?.systemBarsBehavior =
                WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        } else {
            @Suppress("DEPRECATION")
            activity.window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    or View.SYSTEM_UI_FLAG_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                )
        }
    }

    private fun showSystemBars() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.window.insetsController?.show(
                WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars()
            )
        } else {
            @Suppress("DEPRECATION")
            activity.window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_VISIBLE
        }
    }

    private fun exitFullscreenInternal() {
        val viewToRemove = customView ?: return
        val decorView = activity.window.decorView as? FrameLayout
        decorView?.removeView(viewToRemove)
        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        showSystemBars()
        customView = null
        try {
            customViewCallback?.onCustomViewHidden()
        } catch (_: Exception) {}
        customViewCallback = null
        activity.setVideoFullscreenActive(false)
        emitToFlutter("onExitFullscreen", null)
    }

    // ── Video-Focused Picture-in-Picture ──────────────────────────────────────

    private var pipFocusInjected = false

    fun onPiPModeChanged(isInPiP: Boolean) {
        if (!isInPiP && pipFocusInjected && !disposed) {
            pipFocusInjected = false
            mainHandler.post {
                if (!disposed) {
                    webView.evaluateJavascript(
                        """
                        (function(){
                          try {
                            var s = document.getElementById('__w2d_pip_style');
                            if (s) s.remove();
                            document.querySelectorAll('.__w2d_pip_target').forEach(function(el){
                              el.classList.remove('__w2d_pip_target');
                            });
                            document.documentElement.classList.remove('__w2d_pip_root');
                          } catch(e) {}
                        })();
                        """.trimIndent(),
                        null
                    )
                }
            }
        }
    }

    private fun enterVideoFocusedPiP(result: MethodChannel.Result) {
        if (disposed) {
            result.success(mapOf("entered" to false, "reason" to "disposed"))
            return
        }
        // If already in native HTML5 fullscreen video, enter PiP immediately!
        if (customView != null) {
            val ok = activity.enterPiPWithAspectRatio(16, 9)
            result.success(mapOf("entered" to ok, "mode" to "fullscreen_video"))
            return
        }

        val js = """
            (function(){
              try {
                function pickVideo() {
                  var vids = Array.prototype.slice.call(document.querySelectorAll('video'));
                  var playing = vids.filter(function(v){
                    var r = v.getBoundingClientRect();
                    return !v.paused && !v.ended && v.readyState >= 2 && r.width > 40 && r.height > 40;
                  });
                  if (playing.length > 0) return playing[0];
                  var visible = vids.filter(function(v){
                    var r = v.getBoundingClientRect();
                    return (v.readyState >= 1 || v.currentSrc) && r.width > 80 && r.height > 60;
                  });
                  if (visible.length > 0) {
                    visible.sort(function(a,b){
                      var ra = a.getBoundingClientRect(), rb = b.getBoundingClientRect();
                      return (rb.width*rb.height) - (ra.width*ra.height);
                    });
                    return visible[0];
                  }
                  return null;
                }
                function pickPlayerIframe() {
                  var frames = Array.prototype.slice.call(document.querySelectorAll('iframe'));
                  var candidates = frames.filter(function(f){
                    var r = f.getBoundingClientRect();
                    var src = (f.getAttribute('src') || '').toLowerCase();
                    if (r.width < 180 || r.height < 110) return false;
                    if (f.hasAttribute('allowfullscreen') || (f.getAttribute('allow') || '').indexOf('fullscreen') !== -1) return true;
                    return /player|embed|video|stream|watch|youtube|vimeo|dailymotion|mega|vid|mp4|hls/.test(src);
                  });
                  if (candidates.length === 0) return null;
                  candidates.sort(function(a,b){
                    var ra = a.getBoundingClientRect(), rb = b.getBoundingClientRect();
                    return (rb.width*rb.height) - (ra.width*ra.height);
                  });
                  return candidates[0];
                }
                var target = pickVideo() || pickPlayerIframe();
                if (!target) return JSON.stringify({found: false});
                var rect = target.getBoundingClientRect();
                var w = (target.tagName === 'VIDEO' && target.videoWidth > 0) ? target.videoWidth : Math.round(rect.width || 16);
                var h = (target.tagName === 'VIDEO' && target.videoHeight > 0) ? target.videoHeight : Math.round(rect.height || 9);

                var old = document.getElementById('__w2d_pip_style');
                if (old) old.remove();
                var style = document.createElement('style');
                style.id = '__w2d_pip_style';
                style.textContent =
                  'html.__w2d_pip_root, html.__w2d_pip_root body { overflow: hidden !important; background: #000 !important; }' +
                  'html.__w2d_pip_root body * { visibility: hidden !important; }' +
                  '.__w2d_pip_target, .__w2d_pip_target * { visibility: visible !important; }' +
                  '.__w2d_pip_target { position: fixed !important; inset: 0 !important; width: 100vw !important; height: 100vh !important; max-width: 100vw !important; max-height: 100vh !important; margin: 0 !important; padding: 0 !important; z-index: 2147483647 !important; background: #000 !important; object-fit: contain !important; border: 0 !important; }';
                (document.head || document.documentElement).appendChild(style);
                document.documentElement.classList.add('__w2d_pip_root');
                target.classList.add('__w2d_pip_target');
                return JSON.stringify({found: true, w: w, h: h});
              } catch(e) {
                return JSON.stringify({found: false});
              }
            })();
        """.trimIndent()

        webView.evaluateJavascript(js) { raw ->
            try {
                // Unquote JS JSON string
                val cleaned = raw?.trim()?.removeSurrounding("\"")?.replace("\\\"", "\"") ?: ""
                if (cleaned.contains("\"found\":true")) {
                    val wMatch = Regex("\"w\":(\\d+)").find(cleaned)?.groupValues?.get(1)?.toIntOrNull() ?: 16
                    val hMatch = Regex("\"h\":(\\d+)").find(cleaned)?.groupValues?.get(1)?.toIntOrNull() ?: 9
                    pipFocusInjected = true
                    val ok = activity.enterPiPWithAspectRatio(wMatch, hMatch)
                    if (!ok) {
                        onPiPModeChanged(false)
                    }
                    result.success(mapOf("entered" to ok, "mode" to "video_focus"))
                } else {
                    result.success(mapOf("entered" to false, "reason" to "no_video"))
                }
            } catch (_: Exception) {
                result.success(mapOf("entered" to false, "reason" to "error"))
            }
        }
    }

    // ── PlatformView & MethodChannel ──────────────────────────────────────────

    override fun getView(): View = webView

    override fun dispose() {
        disposed = true
        activity.setActiveEngineView(null)
        methodChannel.setMethodCallHandler(null)
        exitFullscreenInternal()
        dismissPopupDialog()
        try {
            webView.removeJavascriptInterface("__web2dockDownload")
            webView.stopLoading()
            webView.webViewClient = WebViewClient()
            webView.webChromeClient = null
            webView.setDownloadListener(null)
            webView.destroy()
        } catch (_: Exception) {}

        // Enforce real Incognito wipe on session exit
        if (isIncognito) {
            ProfileManager.deleteProfile(activity.applicationContext, profileId) {}
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "loadUrl" -> {
                val rawUrl = call.argument<String>("url")
                if (!rawUrl.isNullOrBlank()) {
                    val upgraded = UrlPolicy.upgradeToHttpsIfNeeded(rawUrl, httpsOnlyEnabled, httpExemptHosts)
                        ?: rawUrl
                    lastMainPageLoadMs = System.currentTimeMillis()
                    currentUrl = upgraded
                    UrlPolicy.extractHost(upgraded)?.let { currentPageHost = it }
                    webView.loadUrl(upgraded)
                    result.success(null)
                } else {
                    result.error("INVALID_URL", "URL cannot be empty", null)
                }
            }
            "goBack" -> {
                if (customView != null) {
                    exitFullscreenInternal()
                    result.success(true)
                } else if (webView.canGoBack()) {
                    webView.goBack()
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "goForward" -> {
                if (webView.canGoForward()) {
                    webView.goForward()
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "reload" -> {
                webView.reload()
                result.success(null)
            }
            "stopLoading" -> {
                webView.stopLoading()
                result.success(null)
            }
            "exitFullscreen" -> {
                val wasFullscreen = customView != null
                exitFullscreenInternal()
                result.success(wasFullscreen)
            }
            "onPause" -> {
                // Never pause WebView when background playback is enabled OR PiP is active;
                // never call global pauseTimers() which freezes other WebViews/PiP.
                if (!backgroundPlaybackEnabled && !activity.isInPictureInPictureMode) {
                    webView.onPause()
                }
                result.success(null)
            }
            "onResume" -> {
                webView.onResume()
                result.success(null)
            }
            "updateSettings" -> {
                var needsReload = false
                call.argument<Boolean>("shieldEnabled")?.let {
                    if (it != shieldEnabled) {
                        shieldEnabled = it
                        needsReload = true
                    }
                }
                call.argument<Boolean>("desktopMode")?.let {
                    if (it != desktopMode) {
                        desktopMode = it
                        needsReload = true
                    }
                }
                call.argument<Boolean>("jsEnabled")?.let {
                    if (it != jsEnabled) {
                        jsEnabled = it
                        needsReload = true
                    }
                }
                call.argument<Boolean>("cookiesEnabled")?.let { cookiesEnabled = it }
                call.argument<Boolean>("thirdPartyCookiesEnabled")?.let { thirdPartyCookiesEnabled = it }
                call.argument<Boolean>("forceDarkMode")?.let {
                    if (it != forceDarkMode) {
                        forceDarkMode = it
                        needsReload = true
                    }
                }
                call.argument<Boolean>("popupBlockingEnabled")?.let { popupBlockingEnabled = it }
                call.argument<String>("customUserAgent")?.let {
                    if (it != customUserAgent) {
                        customUserAgent = it
                        needsReload = true
                    }
                }
                call.argument<String>("userAgentMode")?.let {
                    if (it != userAgentMode) {
                        userAgentMode = it
                        needsReload = true
                    }
                }
                call.argument<Boolean>("pinchToZoomEnabled")?.let { pinchToZoomEnabled = it }
                call.argument<Boolean>("openLinksExternally")?.let { openLinksExternally = it }
                call.argument<Boolean>("loadImagesEnabled")?.let {
                    if (it != loadImagesEnabled) {
                        loadImagesEnabled = it
                        needsReload = true
                    }
                }
                call.argument<Boolean>("backgroundPlaybackEnabled")?.let { backgroundPlaybackEnabled = it }
                call.argument<Boolean>("httpsOnlyEnabled")?.let { httpsOnlyEnabled = it }
                call.argument<Number>("textZoom")?.let {
                    textZoom = it.toInt().coerceIn(50, 200)
                }

                applyWebSettings()
                applyCookieSettings()
                if (needsReload && call.argument<Boolean>("reloadIfNeeded") != false) {
                    webView.reload()
                }
                result.success(null)
            }
            "findInPage" -> {
                val query = call.argument<String>("query") ?: ""
                if (query.isEmpty()) {
                    webView.clearMatches()
                } else {
                    webView.findAllAsync(query)
                }
                result.success(null)
            }
            "findNext" -> {
                val forward = call.argument<Boolean>("forward") ?: true
                webView.findNext(forward)
                result.success(null)
            }
            "clearMatches" -> {
                webView.clearMatches()
                result.success(null)
            }
            "getBlockedRequests" -> {
                val snapshot = synchronized(blockedLogLock) { ArrayList(blockedLog) }
                result.success(snapshot)
            }
            "addWhitelistHost" -> {
                val host = call.argument<String>("host")?.lowercase()?.trim()
                if (!host.isNullOrEmpty()) {
                    whitelistedHosts.add(host)
                    webView.reload()
                }
                result.success(true)
            }
            "removeWhitelistHost" -> {
                val host = call.argument<String>("host")?.lowercase()?.trim()
                if (!host.isNullOrEmpty()) {
                    whitelistedHosts.remove(host)
                    webView.reload()
                }
                result.success(true)
            }
            "allowHttpHost" -> {
                val host = call.argument<String>("host")?.lowercase()?.trim()
                val url = call.argument<String>("url")
                if (!host.isNullOrEmpty()) {
                    httpExemptHosts.add(host)
                    if (!url.isNullOrBlank()) {
                        webView.loadUrl(url)
                    }
                }
                result.success(true)
            }
            "enterVideoPiP" -> {
                enterVideoFocusedPiP(result)
            }
            "openExternalBrowser" -> {
                val url = call.argument<String>("url") ?: currentUrl
                if (url.isNotBlank()) {
                    openInCustomTabOrBrowser(url)
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }
}
