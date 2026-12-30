package com.gymtracker

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Keeps the display on while a workout is open (Settings).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gymtracker/screen")
            .setMethodCallHandler { call, result ->
                if (call.method == "keepOn") {
                    val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        // Rest timer outside the app (lib/data/rest_alerts.dart).
        val rest = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gymtracker/rest")
        rest.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        RestService.start(
                            applicationContext,
                            call.argument<Number>("endsAt")!!.toLong(),
                            call.argument<String>("next")!!,
                        )
                        result.success(null)
                    }
                    "stop" -> {
                        RestService.stop(applicationContext)
                        result.success(null)
                    }
                    "access" -> result.success(
                        mapOf(
                            "popUp" to RestPopup.allowed(this),
                            "background" to getSystemService(PowerManager::class.java)
                                .isIgnoringBatteryOptimizations(packageName),
                        ),
                    )
                    "allowPopUp" -> {
                        openForApp(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                        result.success(null)
                    }
                    "allowBackground" -> {
                        @SuppressLint("BatteryLife")
                        val ask = Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS
                        openForApp(ask)
                        result.success(null)
                    }
                    "appInfo" -> {
                        openForApp(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        result.success(null)
                    }
                    "lastAlert" -> result.success(RestService.lastAlert(this))
                    // True once per install, and only without the permission.
                    "firstAsk" -> {
                        val seen = getSharedPreferences("rest", Context.MODE_PRIVATE)
                        val ask = !RestPopup.allowed(this) && !seen.getBoolean("asked", false)
                        if (ask) seen.edit().putBoolean("asked", true).apply()
                        result.success(ask)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("rest", e.message, null)
            }
        }
        RestService.onChanged = { endsAt -> rest.invokeMethod("changed", endsAt) }
        // In-app updates (lib/data/app_updates.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gymtracker/update")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "version" ->
                            result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                        // The installed APK: small updates are built on it.
                        "apk" -> result.success(applicationInfo.sourceDir)
                        "install" -> {
                            openInstaller(File(call.arguments as String))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("update", e.message, null)
                }
            }
    }

    // Not onStart/onStop: Android may report onStop up to 10 seconds after
    // another app was opened, and a rest that ended in between had no pop-up.
    override fun onResume() {
        super.onResume()
        visible = true
    }

    override fun onPause() {
        visible = false
        super.onPause()
    }

    private fun openForApp(action: String) =
        startActivity(Intent(action, Uri.parse("package:$packageName")))

    companion object {
        /** In front: no pop-up over the app itself. */
        var visible = false
            private set
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        RestService.onChanged = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Android asks for confirmation, and for the permission the first time. */
    private fun openInstaller(apk: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
    }
}
