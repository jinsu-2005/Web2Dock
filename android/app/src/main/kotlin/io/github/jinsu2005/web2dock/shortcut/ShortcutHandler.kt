package io.github.jinsu2005.web2dock.shortcut

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.net.Uri
import android.os.Build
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
 * Supports local custom icons first, then remote favicons, then generated letter marks.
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

        val safeLabel = appName.trim().ifEmpty { "Web2Dock App" }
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
        // Priority 1: User-picked local custom icon file
        if (customIconPath.isNotBlank()) {
            try {
                val file = File(customIconPath)
                if (file.exists() && file.isFile) {
                    val decoded = BitmapFactory.decodeFile(file.absolutePath)
                    if (decoded != null) {
                        val rounded = toRoundedBitmap(decoded, 192)
                        decoded.recycle()
                        return IconCompat.createWithBitmap(rounded)
                    }
                }
            } catch (_: Exception) {}
        }

        // Priority 2: Remote favicon
        if (faviconUrl.isNotBlank()) {
            try {
                val bitmap = downloadBitmap(faviconUrl)
                if (bitmap != null) {
                    val rounded = toRoundedBitmap(bitmap, 192)
                    bitmap.recycle()
                    return IconCompat.createWithBitmap(rounded)
                }
            } catch (_: Exception) {}
        }

        // Priority 3: Generated letter badge
        return IconCompat.createWithBitmap(generateLetterIcon(appName, themeColorHex))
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

    private fun toRoundedBitmap(src: Bitmap, size: Int): Bitmap {
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val rect = RectF(0f, 0f, size.toFloat(), size.toFloat())
        val radius = size * 0.22f

        val scaled = Bitmap.createScaledBitmap(src, size, size, true)
        canvas.drawRoundRect(rect, radius, radius, paint)
        paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
        canvas.drawBitmap(scaled, 0f, 0f, paint)
        if (scaled !== src) scaled.recycle()
        return output
    }

    private fun generateLetterIcon(appName: String, themeColorHex: String): Bitmap {
        val size = 192
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)

        val bgColor = try {
            Color.parseColor(themeColorHex)
        } catch (_: Exception) {
            Color.parseColor("#6366F1")
        }

        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = bgColor }
        canvas.drawRoundRect(
            RectF(0f, 0f, size.toFloat(), size.toFloat()),
            size * 0.22f,
            size * 0.22f,
            bgPaint
        )

        val letter = appName.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "W"
        val isLight = ColorUtils.calculateLuminance(bgColor) > 0.6
        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isLight) Color.BLACK else Color.WHITE
            textSize = size * 0.46f
            textAlign = Paint.Align.CENTER
            isFakeBoldText = true
        }
        val yPos = (canvas.height / 2f) - ((textPaint.descent() + textPaint.ascent()) / 2f)
        canvas.drawText(letter, size / 2f, yPos, textPaint)
        return output
    }
}
