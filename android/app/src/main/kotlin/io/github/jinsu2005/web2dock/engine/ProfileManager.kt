package io.github.jinsu2005.web2dock.engine

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import androidx.webkit.Profile
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature

/**
 * Manages true per-WebApp isolation via Jetpack WebKit Multi-Profile API
 * and guarantees all WebView/Cookie/Storage operations execute safely on the UI thread.
 */
object ProfileManager {

    private val mainHandler = Handler(Looper.getMainLooper())

    fun isMultiProfileSupported(): Boolean {
        return WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)
    }

    /**
     * Binds [webView] to an isolated WebKit profile identified by [profileId]
     * and returns that profile (or null if Multi-Profile is unavailable).
     */
    fun bindProfile(webView: WebView, profileId: String?): Profile? {
        if (profileId.isNullOrBlank() || !isMultiProfileSupported()) return null
        return try {
            WebViewCompat.setProfile(webView, profileId)
            ProfileStore.getInstance().getOrCreateProfile(profileId)
        } catch (_: Exception) {
            null
        }
    }

    fun getCookieManager(profileId: String?): CookieManager {
        if (!profileId.isNullOrBlank() && isMultiProfileSupported()) {
            try {
                val profile = ProfileStore.getInstance().getProfile(profileId)
                if (profile != null) return profile.cookieManager
            } catch (_: Exception) {
                // Fall back to default CookieManager
            }
        }
        return CookieManager.getInstance()
    }

    fun getWebStorage(profileId: String?): WebStorage {
        if (!profileId.isNullOrBlank() && isMultiProfileSupported()) {
            try {
                val profile = ProfileStore.getInstance().getProfile(profileId)
                if (profile != null) return profile.webStorage
            } catch (_: Exception) {
                // Fall back to default WebStorage
            }
        }
        return WebStorage.getInstance()
    }

    /**
     * Clears cookies, web storage, and cache for a single WebApp profile safely on the main thread.
     */
    fun clearProfileData(context: Context, profileId: String, onComplete: (Boolean) -> Unit) {
        runOnMain {
            try {
                val cm = getCookieManager(profileId)
                cm.removeAllCookies {
                    cm.flush()
                    try {
                        getWebStorage(profileId).deleteAllData()
                        // Clear disk cache safely on the main thread using a short-lived WebView bound to the profile
                        val tmp = WebView(context.applicationContext)
                        bindProfile(tmp, profileId)
                        tmp.clearCache(true)
                        tmp.clearHistory()
                        tmp.destroy()
                        onComplete(true)
                    } catch (_: Exception) {
                        onComplete(false)
                    }
                }
            } catch (_: Exception) {
                onComplete(false)
            }
        }
    }

    /**
     * Permanently deletes an isolated WebKit profile (used on Uninstall and Incognito exit).
     */
    fun deleteProfile(context: Context, profileId: String, onComplete: (Boolean) -> Unit) {
        runOnMain {
            clearProfileData(context, profileId) {
                if (isMultiProfileSupported()) {
                    try {
                        val deleted = ProfileStore.getInstance().deleteProfile(profileId)
                        onComplete(deleted)
                        return@clearProfileData
                    } catch (_: Exception) {
                        // Profile may still be in use; data was already wiped above
                    }
                }
                onComplete(true)
            }
        }
    }

    /**
     * Clears global + all named Multi-Profile browsing data safely on the main thread.
     * Fixes the v1 crash where WebView was constructed on a background Thread.
     */
    fun clearAllData(
        context: Context,
        clearCache: Boolean,
        clearCookies: Boolean,
        clearStorage: Boolean,
        onComplete: (Boolean) -> Unit
    ) {
        runOnMain {
            try {
                if (clearCookies) {
                    val defaultCm = CookieManager.getInstance()
                    defaultCm.removeAllCookies(null)
                    defaultCm.flush()
                }
                if (clearStorage) {
                    WebStorage.getInstance().deleteAllData()
                }
                if (clearCache) {
                    val tmp = WebView(context.applicationContext)
                    tmp.clearCache(true)
                    tmp.clearHistory()
                    tmp.destroy()
                }

                if (isMultiProfileSupported()) {
                    val store = ProfileStore.getInstance()
                    val names = store.allProfileNames
                    for (name in names) {
                        if (name == Profile.DEFAULT_PROFILE_NAME) continue
                        val profile = store.getProfile(name) ?: continue
                        if (clearCookies) {
                            profile.cookieManager.removeAllCookies(null)
                            profile.cookieManager.flush()
                        }
                        if (clearStorage) {
                            profile.webStorage.deleteAllData()
                        }
                    }
                }
                onComplete(true)
            } catch (_: Exception) {
                onComplete(false)
            }
        }
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }
}
