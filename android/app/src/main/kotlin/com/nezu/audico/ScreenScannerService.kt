package com.nezu.audico

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import java.io.ByteArrayOutputStream
import java.util.Arrays

class ScreenScannerService : Service() {

    companion object {
        const val CHANNEL_ID = "audico_scan"
        const val NOTIFICATION_ID = 7001
        const val EXTRA_RESULT_CODE = "result_code"
        const val EXTRA_RESULT_DATA = "result_data"
        const val ACTION_START = "com.nezu.audico.START_CAPTURE"
        const val ACTION_STOP = "com.nezu.audico.STOP_CAPTURE"
        const val ACTION_UPDATE_TEXT = "com.nezu.audico.UPDATE_TEXT"
        const val EXTRA_STATUS_TEXT = "status_text"

        @Volatile
        var isRunning: Boolean = false

        @Volatile
        var onFrameCaptured: ((ByteArray) -> Unit)? = null

        @Volatile
        var onServiceStopped: (() -> Unit)? = null
    }

    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private val handler = Handler(Looper.getMainLooper())
    private var captureWidth = 540
    private var captureHeight = 960
    private var captureDpi = 160

    private var lastSentFingerprint: IntArray? = null
    private var pendingFrameBytes: ByteArray? = null
    private var pendingFingerprint: IntArray? = null
    private var lastCapturedBytes: ByteArray? = null

    private var windowManager: WindowManager? = null
    private var overlayView: View? = null
    private var overlayLabel: TextView? = null
    private var currentStatusText = "Memindai panel komik..."

    // Debounce 550 ms: hanya kirim frame ke AI setelah layar berhenti bergulir
    private val dispatchPendingRunnable = Runnable {
        if (!isRunning) return@Runnable
        val bytesToSend = pendingFrameBytes ?: return@Runnable
        lastSentFingerprint = pendingFingerprint
        pendingFrameBytes = null
        pendingFingerprint = null
        android.util.Log.d("AudiCoScanner", "Dispatching frame (${bytesToSend.size} bytes) to Flutter")
        overlayLabel?.text = "AudiCo • Menganalisis..."
        onFrameCaptured?.invoke(bytesToSend)
    }

    // Fallback periodic check setiap 2.5 detik jika OnImageAvailable jarang terpicu di MIUI
    private val periodicCheckRunnable = object : Runnable {
        override fun run() {
            if (!isRunning) return
            imageReader?.let { handleIncomingImage(it, forceThrottle = false) }
            handler.postDelayed(this, 2500L)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_UPDATE_TEXT -> {
                val text = intent.getStringExtra(EXTRA_STATUS_TEXT) ?: return START_STICKY
                currentStatusText = text
                overlayLabel?.text = "AudiCo • $text"
                updateNotification(text)
                return START_STICKY
            }
            ACTION_START -> {
                val resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, Activity.RESULT_CANCELED)
                val resultData: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(EXTRA_RESULT_DATA)
                }
                if (resultCode != Activity.RESULT_OK || resultData == null) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                startForegroundWithNotification()
                setupMediaProjection(resultCode, resultData)
                showFloatingOverlay()
                isRunning = true
                handler.removeCallbacks(periodicCheckRunnable)
                handler.postDelayed(periodicCheckRunnable, 1500L)
            }
        }
        return START_STICKY
    }

    private fun startForegroundWithNotification() {
        createNotificationChannel()
        val notification = buildNotification(currentStatusText)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun setupMediaProjection(resultCode: Int, data: Intent) {
        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        mediaProjection = mpm.getMediaProjection(resultCode, data)

        val metrics = DisplayMetrics()
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        @Suppress("DEPRECATION")
        wm.defaultDisplay.getRealMetrics(metrics)

        // Kompresi resolusi lokal (lebar maks 384px) agar upload & pemrosesan visual Gemini cepat (~1-2s)
        val scale = if (metrics.widthPixels > 384) 384f / metrics.widthPixels else 1f
        captureWidth = (metrics.widthPixels * scale).toInt().coerceAtLeast(320)
        captureHeight = (metrics.heightPixels * scale).toInt().coerceAtLeast(560)
        captureDpi = metrics.densityDpi

        imageReader = ImageReader.newInstance(
            captureWidth,
            captureHeight,
            PixelFormat.RGBA_8888,
            2
        ).apply {
            setOnImageAvailableListener({ reader ->
                handleIncomingImage(reader)
            }, handler)
        }

        mediaProjection?.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                stopSelf()
            }
        }, handler)

        virtualDisplay = mediaProjection?.createVirtualDisplay(
            "AudiCoScreenCapture",
            captureWidth,
            captureHeight,
            captureDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            imageReader!!.surface,
            null,
            handler
        )
    }

    private var lastProcessedFrameMs = 0L

    private fun handleIncomingImage(reader: ImageReader, forceThrottle: Boolean = true) {
        val image = reader.acquireLatestImage() ?: return
        val now = System.currentTimeMillis()
        // Batasi pemrosesan bitmap maksimal 2-3x per detik saat user sedang scroll cepat
        if (forceThrottle && (now - lastProcessedFrameMs < 350L)) {
            image.close()
            return
        }
        lastProcessedFrameMs = now

        try {
            val plane = image.planes[0]
            val buffer = plane.buffer
            val pixelStride = plane.pixelStride
            val rowStride = plane.rowStride
            val rowPadding = rowStride - pixelStride * captureWidth

            val rawBitmap = Bitmap.createBitmap(
                captureWidth + rowPadding / pixelStride,
                captureHeight,
                Bitmap.Config.ARGB_8888
            )
            rawBitmap.copyPixelsFromBuffer(buffer)
            val cropped = Bitmap.createBitmap(rawBitmap, 0, 0, captureWidth, captureHeight)
            rawBitmap.recycle()

            val fingerprint = computeFingerprint(cropped)
            val dist = if (lastSentFingerprint == null) 999 else fingerprintDistance(lastSentFingerprint!!, fingerprint)

            val baos = ByteArrayOutputStream()
            cropped.compress(Bitmap.CompressFormat.JPEG, 60, baos)
            val jpegBytes = baos.toByteArray()
            lastCapturedBytes = jpegBytes
            cropped.recycle()

            if (dist >= 4) {
                pendingFrameBytes = jpegBytes
                pendingFingerprint = fingerprint
                // Reset timer debounce 550 ms setiap kali layar berubah
                handler.removeCallbacks(dispatchPendingRunnable)
                handler.postDelayed(dispatchPendingRunnable, 550L)
            }
        } catch (e: Exception) {
            android.util.Log.e("AudiCoScanner", "Capture error: ${e.message}")
        } finally {
            image.close()
        }
    }

    private fun computeFingerprint(bmp: Bitmap): IntArray {
        val sample = IntArray(64)
        val stepX = (bmp.width / 8).coerceAtLeast(1)
        val stepY = (bmp.height / 8).coerceAtLeast(1)
        var idx = 0
        for (y in 0 until 8) {
            for (x in 0 until 8) {
                val px = bmp.getPixel(x * stepX, y * stepY)
                sample[idx++] = ((Color.red(px) + Color.green(px) + Color.blue(px)) / 3)
            }
        }
        return sample
    }

    private fun fingerprintDistance(a: IntArray, b: IntArray): Int {
        var diff = 0
        for (i in a.indices) {
            diff += kotlin.math.abs(a[i] - b[i])
        }
        return diff / a.size
    }

    private fun showFloatingOverlay() {
        if (!Settings.canDrawOverlays(this)) return
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(28, 16, 20, 16)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#E6163B35"))
                cornerRadius = 60f
                setStroke(2, Color.parseColor("#69E9AD"))
            }
        }

        val label = TextView(this).apply {
            text = "AudiCo • Aktif"
            setTextColor(Color.WHITE)
            textSize = 12f
        }
        overlayLabel = label

        val scanNowBtn = TextView(this).apply {
            text = "  ↻"
            setTextColor(Color.parseColor("#7AF0BA"))
            textSize = 15f
            setPadding(14, 4, 6, 4)
            setOnClickListener {
                imageReader?.let { handleIncomingImage(it, forceThrottle = false) }
                val bytes = pendingFrameBytes ?: lastCapturedBytes
                if (bytes != null) {
                    pendingFrameBytes = null
                    overlayLabel?.text = "AudiCo • Menganalisis..."
                    onFrameCaptured?.invoke(bytes)
                }
            }
        }

        val stopBtn = TextView(this).apply {
            text = "  ✕"
            setTextColor(Color.parseColor("#7AF0BA"))
            textSize = 14f
            setPadding(12, 4, 8, 4)
            setOnClickListener { stopSelf() }
        }

        container.addView(label)
        container.addView(scanNowBtn)
        container.addView(stopBtn)

        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = 24
            y = 180
        }

        // Membuat floating pill bisa digeser bebas oleh pengguna saat membaca komik
        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        container.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    params.x = initialX + (event.rawX - initialTouchX).toInt()
                    params.y = initialY + (event.rawY - initialTouchY).toInt()
                    windowManager?.updateViewLayout(container, params)
                    true
                }
                else -> false
            }
        }

        overlayView = container
        try {
            windowManager?.addView(container, params)
        } catch (_: Exception) {
            overlayView = null
        }
    }

    private fun buildNotification(text: String): Notification {
        val stopIntent = Intent(this, ScreenScannerService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this,
            701,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(com.nezu.audico.R.mipmap.ic_launcher)
            .setContentTitle("AudiCo sedang memindai")
            .setContentText(text)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .addAction(com.nezu.audico.R.mipmap.ic_launcher, "Hentikan", stopPendingIntent)
            .build()
    }

    private fun updateNotification(text: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIFICATION_ID, buildNotification(text))
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "AudiCo Scan",
                NotificationManager.IMPORTANCE_LOW
            ).apply { description = "Kontrol scan layar dan audio suasana AudiCo" }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    override fun onDestroy() {
        isRunning = false
        handler.removeCallbacks(dispatchPendingRunnable)
        handler.removeCallbacks(periodicCheckRunnable)
        overlayView?.let {
            try {
                windowManager?.removeView(it)
            } catch (_: Exception) {}
        }
        overlayView = null
        virtualDisplay?.release()
        imageReader?.close()
        mediaProjection?.stop()
        onServiceStopped?.invoke()
        super.onDestroy()
    }
}
