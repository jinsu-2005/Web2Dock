package io.github.jinsu2005.web2dock.shortcut

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.ColorUtils
import androidx.core.graphics.drawable.IconCompat
import io.github.jinsu2005.web2dock.MainActivity
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/**
 * Manages Android home screen shortcuts for Web2Dock WebApps.
 *
 * Uses [IconCompat.createWithAdaptiveBitmap] so the website's own icon fills the
 * launcher tile cleanly without extra white frames. (Note: Android 8+ system launchers
 * enforce a small host-app corner badge on pinned shortcuts as an OS security rule.)
 */
object ShortcutHandler {

    const val EXTRA_APP_ID = "web2dock_app_id"
    const val SHORTCUT_ACTION = "io.github.jinsu2005.web2dock.LAUNCH_APP"

    fun requestPinShortcut(
        context: Context,
        appId: String,
        appName: String,
        themeColor: String,
        faviconUrl: String,
        customIconPath: String = ""
    ): String {
        if (!ShortcutManagerCompat.isRequestPinShortcutSupported(context)) {
            return "NOT_SUPPORTED"
        }

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            action = SHORTCUT_ACTION
            data = Uri.parse("web2dock://app/$appId")
            putExtra(EXTRA_APP_ID, appId)
            addFlags(Intent.FLAG_ACTIVITY_NEW_DOCUMENT)
        }

        val icon = buildIcon(appName, themeColor, faviconUrl, customIconPath)

        val safeLabel = appName.trim().ifEmpty { "WebApp" }
        val shortcut = ShortcutInfoCompat.Builder(context, shortcutId(appId))
            .setShortLabel(safeLabel.take(25))
            .setLongLabel(safeLabel.take(50))
            .setIcon(icon)
            .setIntent(launchIntent)
            .build()

        return try {
            val success = ShortcutManagerCompat.requestPinShortcut(context, shortcut, null)
            if (success) "SUCCESS" else "FAILED"
        } catch (e: Exception) {
            "ERROR_${e.message ?: "unknown"}"
        }
    }

    fun disableShortcut(context: Context, appId: String, message: String = "App removed from Web2Dock") {
        try {
            ShortcutManagerCompat.disableShortcuts(context, listOf(shortcutId(appId)), message)
        } catch (_: Exception) {
            // Best-effort cleanup
        }
    }

    private fun shortcutId(appId: String) = "web2dock_app_$appId"

    private fun buildIcon(
        appName: String,
        themeColorHex: String,
        faviconUrl: String,
        customIconPath: String
    ): IconCompat {
        val bgColor = parseColorSafe(themeColorHex)

        // Priority 1: User-picked local custom icon file
        if (customIconPath.isNotBlank()) {
            try {
                val file = File(customIconPath)
                if (file.exists() && file.isFile) {
                    val decoded = BitmapFactory.decodeFile(file.absolutePath)
                    if (decoded != null) {
                        val adaptive = toAdaptiveBitmap(decoded, bgColor, fillFullBleed = true)
                        decoded.recycle()
                        return IconCompat.createWithAdaptiveBitmap(adaptive)
                    }
                }
            } catch (_: Exception) {}
        }

        // Priority 2: Remote favicon
        if (faviconUrl.isNotBlank()) {
            try {
                val bitmap = downloadBitmap(faviconUrl)
                if (bitmap != null) {
                    val adaptive = toAdaptiveBitmap(bitmap, bgColor, fillFullBleed = false)
                    bitmap.recycle()
                    return IconCompat.createWithAdaptiveBitmap(adaptive)
                }
            } catch (_: Exception) {}
        }

        // Priority 3: Generated crisp adaptive letter tile
        return IconCompat.createWithAdaptiveBitmap(generateAdaptiveLetterIcon(appName, bgColor))
    }

    private fun downloadBitmap(url: String): Bitmap? {
        var connection: HttpURLConnection? = null
        return try {
            connection = (URL(url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 5000
                readTimeout = 5000
                instanceFollowRedirects = true
            }
            connection.connect()
            if (connection.responseCode in 200..299) {
                connection.inputStream.use { BitmapFactory.decodeStream(it) }
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            connection?.disconnect()
        }
    }

    /**
     * Produces a 216x216 adaptive icon bitmap where the artwork is centered within Android's
     * safe zone (or full-bleed for user-cropped icons) on a smart tone-matched backdrop
     * so favicons never get double-framed inside a clashing dark box.
     */
    private fun toAdaptiveBitmap(src: Bitmap, fallbackBg: Int, fillFullBleed: Boolean): Bitmap {
        val size = 216
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

        val backdrop = if (fillFullBleed) fallbackBg else pickIconBackdrop(src)
        canvas.drawColor(backdrop)

        val inset = if (fillFullBleed) 0f else size * 0.18f
        val dst = RectF(inset, inset, size - inset, size - inset)
        canvas.drawBitmap(src, null, dst, paint)
        return output
    }

    private fun pickIconBackdrop(src: Bitmap): Int {
        val w = src.width
        val h = src.height
        if (w <= 0 || h <= 0) return Color.WHITE

        // Check corner pixels: if the favicon has an opaque background, extend its color seamlessly
        val corners = intArrayOf(
            src.getPixel(0, 0),
            src.getPixel(w - 1, 0),
            src.getPixel(0, h - 1),
            src.getPixel(w - 1, h - 1)
        )
        val opaqueCorners = corners.filter { Color.alpha(it) >= 240 }
        if (opaqueCorners.size >= 3) {
            return opaqueCorners.first()
        }

        // Transparent favicon: pick white for colorful/dark glyphs, dark slate for near-white glyphs
        var lumSum = 0.0
        var count = 0
        val stepX = (w / 6).coerceAtLeast(1)
        val stepY = (h / 6).coerceAtLeast(1)
        var y = 0
        while (y < h) {
            var x = 0
            while (x < w) {
                val px = src.getPixel(x, y)
                if (Color.alpha(px) > 128) {
                    lumSum += ColorUtils.calculateLuminance(px)
                    count++
                }
                x += stepX
            }
            y += stepY
        }
        val avgLum = if (count > 0) lumSum / count else 0.5
        return if (avgLum > 0.78) Color.parseColor("#0F172A") else Color.WHITE
    }

    private fun generateAdaptiveLetterIcon(appName: String, bgColor: Int): Bitmap {
        val size = 216
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        canvas.drawColor(bgColor)

        val letter = appName.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "W"
        val isLight = ColorUtils.calculateLuminance(bgColor) > 0.6
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isLight) Color.BLACK else Color.WHITE
            textSize = size * 0.36f
            textAlign = Paint.Align.CENTER
            isFakeBoldText = true
        }
        val yPos = (canvas.height / 2f) - ((textPaint.descent() + textPaint.ascent()) / 2f)
        canvas.drawText(letter, size / 2f, yPos, textPaint)
        return output
    }

    private fun parseColorSafe(hex: String): Int {
        return try {
            Color.parseColor(hex)
        } catch (_: Exception) {
            Color.parseColor("#6366F1")
        }
    }
}
