package io.github.jinsu2005.web2dock

import android.Manifest
import android.app.ActivityManager
import android.app.PictureInPictureParams
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import android.util.Rational
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebView
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.browser.customtabs.CustomTabsIntent
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.github.jinsu2005.web2dock.engine.ProfileManager
import io.github.jinsu2005.web2dock.engine.ShieldRuleEngine
import io.github.jinsu2005.web2dock.engine.Web2DockEngineFactory
import io.github.jinsu2005.web2dock.engine.Web2DockEngineView
import io.github.jinsu2005.web2dock.security.BiometricHelper
import io.github.jinsu2005.web2dock.security.UrlPolicy
import io.github.jinsu2005.web2dock.shortcut.ShortcutHandler
import java.io.File
import java.lang.ref.WeakReference
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.URL
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val SYSTEM_CHANNEL = "io.github.jinsu2005.web2dock/system"
        private const val SHORTCUT_CHANNEL = "io.github.jinsu2005.web2dock/shortcut"
        private const val SHIELD_CHANNEL = "io.github.jinsu2005.web2dock/shield"
        private const val STORAGE_CHANNEL = "io.github.jinsu2005.web2dock/storage"
        private const val PERM_PREFS = "web2dock_perm_history"
    }

    data class PermissionOutcome(
        val grants: Map<String, Boolean>,
        val permanentlyDenied: Set<String>
    )

    private val backgroundExecutor: ExecutorService = Executors.newCachedThreadPool()
    private val shieldExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private var systemChannel: MethodChannel? = null
    private var shortcutChannel: MethodChannel? = null
    private var pendingShortcutAppId: String? = null
    private var pendingCatalogFeedUrl: String? = null
    @Volatile private var videoFullscreenActive: Boolean = false
    private var activeEngineRef: WeakReference<Web2DockEngineView>? = null

    // Activity Result Launchers for WebView file uploads, JSON import & runtime permissions
    private var pendingFilePathCallback: ValueCallback<Array<Uri>>? = null
    private lateinit var fileChooserLauncher: ActivityResultLauncher<Intent>

    private var pendingJsonPickerResult: MethodChannel.Result? = null
    private lateinit var jsonPickerLauncher: ActivityResultLauncher<Array<String>>

    private var pendingPermissionCallback: ((PermissionOutcome) -> Unit)? = null
    private var pendingRequestedPermissions: List<String> = emptyList()
    private lateinit var permissionLauncher: ActivityResultLauncher<Array<String>>

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        fileChooserLauncher = registerForActivityResult(
            ActivityResultContracts.StartActivityForResult()
        ) { result ->
            val callback = pendingFilePathCallback
            pendingFilePathCallback = null
            if (callback == null) return@registerForActivityResult

            val uris = WebChromeClient.FileChooserParams.parseResult(result.resultCode, result.data)
            if (uris != null) {
                callback.onReceiveValue(uris)
            } else {
                val clipData = result.data?.clipData
                if (result.resultCode == RESULT_OK && clipData != null && clipData.itemCount > 0) {
                    val list = Array(clipData.itemCount) { i -> clipData.getItemAt(i).uri }
                    callback.onReceiveValue(list)
                } else {
                    callback.onReceiveValue(null)
                }
            }
        }

        jsonPickerLauncher = registerForActivityResult(
            ActivityResultContracts.OpenDocument()
        ) { uri ->
            val pending = pendingJsonPickerResult
            pendingJsonPickerResult = null
            if (pending == null) return@registerForActivityResult
            if (uri == null) {
                pending.success(null)
                return@registerForActivityResult
            }
            runOnBackground {
                try {
                    val maxBytes = 2 * 1024 * 1024
                    var displayName = "catalog.json"
                    contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                        if (c.moveToFirst()) {
                            val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                            if (idx >= 0) {
                                displayName = c.getString(idx) ?: displayName
                            }
                        }
                    }
                    val bytes = contentResolver.openInputStream(uri)?.use { stream ->
                        val buf = ByteArray(maxBytes + 1)
                        var offset = 0
                        while (offset < buf.size) {
                            val read = stream.read(buf, offset, buf.size - offset)
                            if (read <= 0) break
                            offset += read
                        }
                        if (offset > maxBytes) {
                            throw IllegalArgumentException("File exceeds 2 MB limit")
                        }
                        buf.copyOf(offset)
                    } ?: throw IllegalStateException("Could not open selected file")

                    val content = String(bytes, Charsets.UTF_8)
                    runOnUiThread {
                        pending.success(mapOf("name" to displayName, "content" to content))
                    }
                } catch (e: Exception) {
                    runOnUiThread {
                        pending.error("READ_FAILED", e.localizedMessage ?: "Could not read file", null)
                    }
                }
            }
        }

        permissionLauncher = registerForActivityResult(
            ActivityResultContracts.RequestMultiplePermissions()
        ) { grants ->
            val callback = pendingPermissionCallback
            val requested = pendingRequestedPermissions
            pendingPermissionCallback = null
            pendingRequestedPermissions = emptyList()

            val prefs = getSharedPreferences(PERM_PREFS, Context.MODE_PRIVATE)
            val editor = prefs.edit()
            val fullGrants = HashMap<String, Boolean>()
            val permDenied = HashSet<String>()

            for (perm in requested) {
                editor.putBoolean(perm, true)
                val granted = grants[perm] == true ||
                    ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED
                fullGrants[perm] = granted
                if (!granted && !ActivityCompat.shouldShowRequestPermissionRationale(this, perm)) {
                    permDenied.add(perm)
                }
            }
            editor.apply()

            callback?.invoke(PermissionOutcome(fullGrants, permDenied))
        }

        handleIncomingIntent(intent)

        // Pre-warm WebView package lookup off the main thread for snappier first-session startup
        runOnBackground {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    WebView.getCurrentWebViewPackage()
                }
            } catch (_: Exception) {}
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    override fun onDestroy() {
        pendingFilePathCallback?.onReceiveValue(null)
        pendingFilePathCallback = null
        pendingJsonPickerResult?.success(null)
        pendingJsonPickerResult = null
        pendingPermissionCallback = null
        backgroundExecutor.shutdown()
        shieldExecutor.shutdown()
        super.onDestroy()
    }

    fun setActiveEngineView(view: Web2DockEngineView?) {
        activeEngineRef = if (view != null) WeakReference(view) else null
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Auto-enter Picture-in-Picture ONLY when a fullscreen video stream is active
        if (videoFullscreenActive && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            enterPiPWithAspectRatio(16, 9)
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        activeEngineRef?.get()?.onPiPModeChanged(isInPictureInPictureMode)
        systemChannel?.invokeMethod("onPiPModeChanged", isInPictureInPictureMode)
    }

    fun setVideoFullscreenActive(active: Boolean) {
        videoFullscreenActive = active
    }

    fun enterPiPWithAspectRatio(width: Int, height: Int): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val safeW = width.coerceAtLeast(1)
            val safeH = height.coerceAtLeast(1)
            val ratio = safeW.toFloat() / safeH.toFloat()
            // Android PiP strictly requires aspect ratio within [0.4184, 2.39]
            val clamped = when {
                ratio < 0.45f -> Rational(9, 20)
                ratio > 2.35f -> Rational(21, 9)
                else -> Rational(safeW.coerceAtMost(1000), safeH.coerceAtMost(1000))
            }
            val builder = PictureInPictureParams.Builder().setAspectRatio(clamped)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setSeamlessResizeEnabled(true)
            }
            enterPictureInPictureMode(builder.build())
        } catch (_: Exception) {
            false
        }
    }

    fun runOnBackground(task: () -> Unit) {
        if (!backgroundExecutor.isShutdown) {
            backgroundExecutor.execute(task)
        }
    }

    fun preResolveHost(host: String?) {
        val clean = host?.trim()?.lowercase() ?: return
        if (clean.isEmpty()) return
        runOnBackground {
            try {
                InetAddress.getByName(clean)
            } catch (_: Exception) {}
        }
    }

    fun launchFileChooser(
        filePathCallback: ValueCallback<Array<Uri>>,
        params: WebChromeClient.FileChooserParams?
    ): Boolean {
        pendingFilePathCallback?.onReceiveValue(null)
        pendingFilePathCallback = filePathCallback
        return try {
            val intent = params?.createIntent() ?: Intent(Intent.ACTION_GET_CONTENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
            }
            if (params?.mode == WebChromeClient.FileChooserParams.MODE_OPEN_MULTIPLE) {
                intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            }
            fileChooserLauncher.launch(intent)
            true
        } catch (_: Exception) {
            pendingFilePathCallback?.onReceiveValue(null)
            pendingFilePathCallback = null
            false
        }
    }

    fun requestRuntimePermissionsDetailed(
        permissions: List<String>,
        onResult: (PermissionOutcome) -> Unit
    ) {
        val currentGrants = HashMap<String, Boolean>()
        val missing = ArrayList<String>()
        for (perm in permissions) {
            val granted = ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED
            currentGrants[perm] = granted
            if (!granted) missing.add(perm)
        }
        if (missing.isEmpty()) {
            onResult(PermissionOutcome(currentGrants, emptySet()))
            return
        }

        pendingPermissionCallback?.invoke(PermissionOutcome(currentGrants, emptySet()))
        pendingPermissionCallback = { outcome ->
            val merged = HashMap(currentGrants)
            merged.putAll(outcome.grants)
            onResult(PermissionOutcome(merged, outcome.permanentlyDenied))
        }
        pendingRequestedPermissions = missing
        try {
            permissionLauncher.launch(missing.toTypedArray())
        } catch (_: Exception) {
            pendingPermissionCallback = null
            pendingRequestedPermissions = emptyList()
            onResult(PermissionOutcome(currentGrants, emptySet()))
        }
    }

    private fun readOsPermissionStatus(permissions: List<String>): String {
        val anyGranted = permissions.any {
            ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
        }
        if (anyGranted) return "granted"

        val prefs = getSharedPreferences(PERM_PREFS, Context.MODE_PRIVATE)
        val wasAskedBefore = permissions.any { prefs.getBoolean(it, false) }
        if (!wasAskedBefore) return "not_asked"

        val canAskAgain = permissions.any {
            ActivityCompat.shouldShowRequestPermissionRationale(this, it)
        }
        return if (canAskAgain) "denied" else "permanently_denied"
    }

    private fun openAppSettingsIntent(): Boolean {
        return try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null)
            )
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        val data = intent.data
        if (data?.scheme == "web2dock" && data.host == "catalog") {
            val rawUrl = data.getQueryParameter("url")?.trim()
            if (!rawUrl.isNullOrEmpty()) {
                val kind = UrlPolicy.classifyUrl(rawUrl)
                if (kind == UrlPolicy.UrlSchemeKind.HTTP || kind == UrlPolicy.UrlSchemeKind.HTTPS) {
                    pendingCatalogFeedUrl = rawUrl
                    systemChannel?.invokeMethod("onCatalogFeedDeepLink", rawUrl)
                }
            }
            intent.data = null
            return
        }
        if (intent.action == ShortcutHandler.SHORTCUT_ACTION ||
            (data?.scheme == "web2dock" && data.host == "app")
        ) {
            val rawAppId = intent.getStringExtra(ShortcutHandler.EXTRA_APP_ID)
                ?: data?.lastPathSegment
            if (UrlPolicy.isValidAppId(rawAppId)) {
                pendingShortcutAppId = rawAppId
                shortcutChannel?.invokeMethod("onLaunchApp", rawAppId)
            }
            intent.data = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "web2dock_webview",
            Web2DockEngineFactory(this, flutterEngine.dartExecutor.binaryMessenger)
        )

        // ── System Channel ────────────────────────────────────────────────────
        systemChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SYSTEM_CHANNEL
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "enterPiP" -> {
                        val w = (call.argument<Number>("width"))?.toInt() ?: 16
                        val h = (call.argument<Number>("height"))?.toInt() ?: 9
                        result.success(enterPiPWithAspectRatio(w, h))
                    }
                    "preResolveHost" -> {
                        val host = call.argument<String>("host")
                        preResolveHost(host)
                        result.success(true)
                    }
                    "getOsPermissionStatuses" -> {
                        result.success(
                            mapOf(
                                "Camera" to readOsPermissionStatus(listOf(Manifest.permission.CAMERA)),
                                "Microphone" to readOsPermissionStatus(listOf(Manifest.permission.RECORD_AUDIO)),
                                "Location" to readOsPermissionStatus(
                                    listOf(
                                        Manifest.permission.ACCESS_FINE_LOCATION,
                                        Manifest.permission.ACCESS_COARSE_LOCATION
                                    )
                                )
                            )
                        )
                    }
                    "requestOsPermission" -> {
                        val resource = call.argument<String>("resource") ?: ""
                        val perms = when (resource) {
                            "Camera" -> listOf(Manifest.permission.CAMERA)
                            "Microphone" -> listOf(Manifest.permission.RECORD_AUDIO)
                            "Location" -> listOf(
                                Manifest.permission.ACCESS_FINE_LOCATION,
                                Manifest.permission.ACCESS_COARSE_LOCATION
                            )
                            else -> emptyList()
                        }
                        if (perms.isEmpty()) {
                            result.success("granted")
                        } else {
                            requestRuntimePermissionsDetailed(perms) { outcome ->
                                val anyGranted = outcome.grants.values.any { it }
                                val status = when {
                                    anyGranted -> "granted"
                                    outcome.permanentlyDenied.isNotEmpty() -> "permanently_denied"
                                    else -> "denied"
                                }
                                result.success(status)
                            }
                        }
                    }
                    "openAppSettings" -> {
                        result.success(openAppSettingsIntent())
                    }
                    "pickJsonFile" -> {
                        pendingJsonPickerResult?.success(null)
                        pendingJsonPickerResult = result
                        try {
                            jsonPickerLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
                        } catch (e: Exception) {
                            pendingJsonPickerResult = null
                            result.error("PICKER_ERROR", e.localizedMessage, null)
                        }
                    }
                    "getInitialCatalogUrl" -> {
                        result.success(pendingCatalogFeedUrl)
                        pendingCatalogFeedUrl = null
                    }
                    "updateTaskDescription" -> {
                        val label = call.argument<String>("label") ?: "Web2Dock"
                        val themeColorHex = call.argument<String>("themeColor") ?: "#6366F1"
                        val faviconUrl = call.argument<String>("faviconUrl") ?: ""
                        val customIconPath = call.argument<String>("customIconPath") ?: ""

                        val color = try {
                            Color.parseColor(themeColorHex)
                        } catch (_: Exception) {
                            Color.parseColor("#6366F1")
                        }

                        runOnBackground {
                            val bitmap = loadIconBitmap(customIconPath, faviconUrl)
                            runOnUiThread {
                                if (!isFinishing && !isDestroyed) {
                                    @Suppress("DEPRECATION")
                                    val desc = ActivityManager.TaskDescription(label, bitmap, color)
                                    setTaskDescription(desc)
                                }
                            }
                        }
                        result.success(true)
                    }
                    "isBiometricAvailable" -> {
                        result.success(BiometricHelper.isAvailable(this@MainActivity))
                    }
                    "authenticateBiometric" -> {
                        val title = call.argument<String>("title") ?: "Unlock App"
                        val subtitle = call.argument<String>("subtitle") ?: "Verify your identity to continue"
                        BiometricHelper.authenticate(this@MainActivity, title, subtitle) { ok ->
                            result.success(ok)
                        }
                    }
                    "getPrivateDnsStatus" -> {
                        result.success(readPrivateDnsStatus())
                    }
                    "isMultiProfileSupported" -> {
                        result.success(ProfileManager.isMultiProfileSupported())
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        val kind = UrlPolicy.classifyUrl(url)
                        if (kind == UrlPolicy.UrlSchemeKind.HTTP || kind == UrlPolicy.UrlSchemeKind.HTTPS) {
                            try {
                                val ct = CustomTabsIntent.Builder().setShowTitle(true).build()
                                ct.launchUrl(this@MainActivity, Uri.parse(url))
                                result.success(true)
                            } catch (_: Exception) {
                                try {
                                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                                    result.success(true)
                                } catch (e: Exception) {
                                    result.error("ERROR", e.localizedMessage, null)
                                }
                            }
                        } else {
                            result.error("INVALID_URL", "Only HTTP/HTTPS URLs are supported", null)
                        }
                    }
                    "openNetworkSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_WIRELESS_SETTINGS)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ERROR", e.localizedMessage, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // ── Shortcut Channel ──────────────────────────────────────────────────
        shortcutChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SHORTCUT_CHANNEL
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pinShortcut" -> {
                        val appId = call.argument<String>("appId") ?: ""
                        val appName = call.argument<String>("appName") ?: ""
                        val themeColor = call.argument<String>("themeColor") ?: "#6366F1"
                        val faviconUrl = call.argument<String>("faviconUrl") ?: ""
                        val customIconPath = call.argument<String>("customIconPath") ?: ""

                        if (!UrlPolicy.isValidAppId(appId)) {
                            result.success("INVALID_APP_ID")
                            return@setMethodCallHandler
                        }

                        runOnBackground {
                            val status = ShortcutHandler.requestPinShortcut(
                                this@MainActivity,
                                appId,
                                appName,
                                themeColor,
                                faviconUrl,
                                customIconPath
                            )
                            runOnUiThread { result.success(status) }
                        }
                    }
                    "disableShortcut" -> {
                        val appId = call.argument<String>("appId") ?: ""
                        if (UrlPolicy.isValidAppId(appId)) {
                            ShortcutHandler.disableShortcut(this@MainActivity, appId)
                        }
                        result.success(true)
                    }
                    "getInitialAppId" -> {
                        result.success(pendingShortcutAppId)
                        pendingShortcutAppId = null
                    }
                    else -> result.notImplemented()
                }
            }
        }

        // ── Shield Channel ────────────────────────────────────────────────────
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SHIELD_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "loadFilterLists" -> {
                    @Suppress("UNCHECKED_CAST")
                    val paths = call.argument<List<String>>("filePaths") ?: emptyList()
                    shieldExecutor.execute {
                        val loaded = ShieldRuleEngine.loadFromFiles(paths)
                        runOnUiThread {
                            result.success(
                                mapOf(
                                    "loadedFiles" to loaded,
                                    "networkRules" to ShieldRuleEngine.getRuleCount(),
                                    "cosmeticRules" to ShieldRuleEngine.getCosmeticRuleCount()
                                )
                            )
                        }
                    }
                }
                "clearRules" -> {
                    ShieldRuleEngine.clearRules()
                    result.success(true)
                }
                "getRuleCount" -> {
                    result.success(ShieldRuleEngine.getRuleCount())
                }
                "getStats" -> {
                    result.success(
                        mapOf(
                            "networkRules" to ShieldRuleEngine.getRuleCount(),
                            "cosmeticRules" to ShieldRuleEngine.getCosmeticRuleCount()
                        )
                    )
                }
                else -> result.notImplemented()
            }
        }

        // ── Storage / Isolation Channel ───────────────────────────────────────
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            STORAGE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "clearCache" -> {
                    ProfileManager.clearAllData(this, clearCache = true, clearCookies = false, clearStorage = false) {
                        result.success(it)
                    }
                }
                "clearCookies" -> {
                    ProfileManager.clearAllData(this, clearCache = false, clearCookies = true, clearStorage = false) {
                        result.success(it)
                    }
                }
                "clearWebStorage" -> {
                    ProfileManager.clearAllData(this, clearCache = false, clearCookies = false, clearStorage = true) {
                        result.success(it)
                    }
                }
                "clearAllData" -> {
                    ProfileManager.clearAllData(this, clearCache = true, clearCookies = true, clearStorage = true) {
                        result.success(it)
                    }
                }
                "clearProfileData" -> {
                    val profileId = call.argument<String>("profileId") ?: ""
                    if (profileId.isBlank()) {
                        result.success(false)
                    } else {
                        ProfileManager.clearProfileData(this, profileId) { result.success(it) }
                    }
                }
                "deleteProfile" -> {
                    val profileId = call.argument<String>("profileId") ?: ""
                    if (profileId.isBlank()) {
                        result.success(false)
                    } else {
                        ProfileManager.deleteProfile(this, profileId) { result.success(it) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun readPrivateDnsStatus(): Map<String, Any> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return mapOf("supported" to false, "active" to false, "server" to "")
        }
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = cm.activeNetwork
            val props = cm.getLinkProperties(network)
            val active = props?.isPrivateDnsActive ?: false
            val server = props?.privateDnsServerName ?: ""
            mapOf("supported" to true, "active" to active, "server" to server)
        } catch (_: Exception) {
            mapOf("supported" to true, "active" to false, "server" to "")
        }
    }

    private fun loadIconBitmap(customIconPath: String, faviconUrl: String): Bitmap? {
        if (customIconPath.isNotBlank()) {
            try {
                val f = File(customIconPath)
                if (f.exists() && f.isFile) {
                    BitmapFactory.decodeFile(f.absolutePath)?.let { return it }
                }
            } catch (_: Exception) {}
        }
        if (faviconUrl.isNotBlank()) {
            var conn: HttpURLConnection? = null
            try {
                conn = (URL(faviconUrl).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 4000
                    readTimeout = 4000
                    instanceFollowRedirects = true
                }
                conn.connect()
                if (conn.responseCode in 200..299) {
                    return conn.inputStream.use { BitmapFactory.decodeStream(it) }
                }
            } catch (_: Exception) {
            } finally {
                conn?.disconnect()
            }
        }
        return null
    }
}
