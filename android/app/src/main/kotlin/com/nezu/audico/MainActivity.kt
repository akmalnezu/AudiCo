package com.nezu.audico

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val notifChannelName = "audico/notifications"
    private val scannerChannelName = "audico/scanner"
    private val storageChannelName = "audico/storage"
    private val frameEventChannelName = "audico/screen_frames"

    private val notificationPermissionRequest = 7002
    private val mediaProjectionRequest = 7003

    private var pendingScanResult: MethodChannel.Result? = null
    private var frameEventSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Channel notifikasi lama (dipertahankan untuk kompatibilitas)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, notifChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "showScanNotification" -> {
                        requestNotificationPermissionIfNeeded()
                        result.success(null)
                    }
                    "hideScanNotification" -> {
                        NotificationManagerCompat.from(this).cancel(ScreenScannerService.NOTIFICATION_ID)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // Channel penyimpanan token login persisten (SharedPreferences)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, storageChannelName)
            .setMethodCallHandler { call, result ->
                val prefs = getSharedPreferences("audico_auth", Context.MODE_PRIVATE)
                when (call.method) {
                    "saveToken" -> {
                        val token = call.argument<String>("token")
                        prefs.edit().putString("jwt_token", token).apply()
                        result.success(true)
                    }
                    "loadToken" -> {
                        result.success(prefs.getString("jwt_token", null))
                    }
                    "clearToken" -> {
                        prefs.edit().remove("jwt_token").apply()
                        result.success(true)
                    }
                    "getAppFilesDir" -> {
                        result.success(filesDir.absolutePath)
                    }
                    else -> result.notImplemented()
                }
            }

        // Channel utama scanner layar native (MediaProjection + Overlay + Haptic)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, scannerChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasOverlayPermission" -> {
                        result.success(Settings.canDrawOverlays(this))
                    }
                    "requestOverlayPermission" -> {
                        if (!Settings.canDrawOverlays(this)) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(intent)
                        }
                        result.success(Settings.canDrawOverlays(this))
                    }
                    "requestNotificationPermission" -> {
                        requestNotificationPermissionIfNeeded()
                        result.success(true)
                    }
                    "startScreenScan" -> {
                        requestNotificationPermissionIfNeeded()
                        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                        pendingScanResult = result
                        @Suppress("DEPRECATION")
                        startActivityForResult(mpm.createScreenCaptureIntent(), mediaProjectionRequest)
                    }
                    "stopScreenScan" -> {
                        val stopIntent = Intent(this, ScreenScannerService::class.java).apply {
                            action = ScreenScannerService.ACTION_STOP
                        }
                        startService(stopIntent)
                        result.success(true)
                    }
                    "isScanning" -> {
                        result.success(ScreenScannerService.isRunning)
                    }
                    "updateScanOverlay" -> {
                        val text = call.argument<String>("text") ?: "Aktif"
                        if (ScreenScannerService.isRunning) {
                            val updateIntent = Intent(this, ScreenScannerService::class.java).apply {
                                action = ScreenScannerService.ACTION_UPDATE_TEXT
                                putExtra(ScreenScannerService.EXTRA_STATUS_TEXT, text)
                            }
                            startService(updateIntent)
                        }
                        result.success(null)
                    }
                    "triggerHaptic" -> {
                        triggerCombatHaptic()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // EventChannel untuk mengalirkan frame JPEG hasil tangkapan layar ke Flutter
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, frameEventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    frameEventSink = events
                    ScreenScannerService.onFrameCaptured = { bytes ->
                        runOnUiThread { frameEventSink?.success(bytes) }
                    }
                    ScreenScannerService.onServiceStopped = {
                        runOnUiThread { frameEventSink?.success("STOPPED") }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    frameEventSink = null
                    ScreenScannerService.onFrameCaptured = null
                    ScreenScannerService.onServiceStopped = null
                }
            })
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ActivityCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                notificationPermissionRequest
            )
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == mediaProjectionRequest) {
            val cb = pendingScanResult
            pendingScanResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {
                val serviceIntent = Intent(this, ScreenScannerService::class.java).apply {
                    action = ScreenScannerService.ACTION_START
                    putExtra(ScreenScannerService.EXTRA_RESULT_CODE, resultCode)
                    putExtra(ScreenScannerService.EXTRA_RESULT_DATA, data)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(serviceIntent)
                } else {
                    startService(serviceIntent)
                }
                cb?.success(true)
            } else {
                cb?.success(false)
            }
        }
    }

    private fun triggerCombatHaptic() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator.vibrate(
                    VibrationEffect.createOneShot(90, VibrationEffect.DEFAULT_AMPLITUDE)
                )
            } else {
                @Suppress("DEPRECATION")
                val v = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    v.vibrate(VibrationEffect.createOneShot(90, VibrationEffect.DEFAULT_AMPLITUDE))
                } else {
                    @Suppress("DEPRECATION")
                    v.vibrate(90)
                }
            }
        } catch (_: Exception) {
            // Abaikan jika perangkat tidak memiliki motor getar
        }
    }
}
