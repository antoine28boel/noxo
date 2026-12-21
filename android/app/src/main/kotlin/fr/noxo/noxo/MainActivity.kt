package fr.noxo.noxo

import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Noxo TV. The Dart side (lib/tv/tv_platform.dart) asks through the
 * "noxo/tv" channel for what only Android can do: list and launch the
 * installed apps, open a site, open the TV settings.
 */
class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "noxo/tv")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Drawing every banner takes a moment: not on the UI thread.
                    "listApps" -> worker.execute {
                        val apps = try {
                            listApps()
                        } catch (e: Exception) {
                            emptyList<Map<String, Any>>()
                        }
                        main.post { result.success(apps) }
                    }
                    "launchApp" -> result.success(launchApp(call.argument<String>("package") ?: ""))
                    "openUrl" -> result.success(
                        openUrl(call.argument<String>("url") ?: "", call.argument<String>("browser"))
                    )
                    "openSettings" -> result.success(start(Intent(Settings.ACTION_SETTINGS)))
                    else -> result.notImplemented()
                }
            }
    }

    /** TV apps first (they have a banner), then the other launchable apps. */
    private fun listApps(): List<Map<String, Any>> {
        val pm = packageManager
        val found = LinkedHashMap<String, Map<String, Any>>()
        for (category in listOf(Intent.CATEGORY_LEANBACK_LAUNCHER, Intent.CATEGORY_LAUNCHER)) {
            val intent = Intent(Intent.ACTION_MAIN).addCategory(category)
            for (info in pm.queryIntentActivities(intent, 0)) {
                val pkg = info.activityInfo.packageName
                if (pkg == packageName || found.containsKey(pkg)) continue
                val banner = info.activityInfo.loadBanner(pm)
                    ?: info.activityInfo.applicationInfo.loadBanner(pm)
                val image = if (banner != null) png(banner, 320, 180) else png(info.loadIcon(pm), 128, 128)
                found[pkg] = mapOf(
                    "package" to pkg,
                    "label" to info.loadLabel(pm).toString(),
                    "banner" to (banner != null),
                    "image" to image,
                )
            }
        }
        return found.values.sortedBy { (it["label"] as String).lowercase() }
    }

    private fun png(drawable: Drawable, width: Int, height: Int): ByteArray {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, width, height)
        drawable.draw(Canvas(bitmap))
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        bitmap.recycle()
        return out.toByteArray()
    }

    private fun launchApp(pkg: String): Boolean {
        if (pkg.isEmpty()) return false
        val intent = packageManager.getLeanbackLaunchIntentForPackage(pkg)
            ?: packageManager.getLaunchIntentForPackage(pkg)
            ?: return false
        return start(intent)
    }

    /** Opens [url] in [browser] if given and installed, else in the default one. */
    private fun openUrl(url: String, browser: String?): Boolean {
        if (url.isEmpty()) return false
        if (!browser.isNullOrEmpty()) {
            val chosen = Intent(Intent.ACTION_VIEW, Uri.parse(url)).setPackage(browser)
            if (start(chosen)) return true
        }
        return start(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    }

    private fun start(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        } catch (e: SecurityException) {
            false
        }
    }
}
