package com.example.meditation_timer

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.database.ContentObserver
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.pravera.flutter_foreground_task.FlutterForegroundTaskLifecycleListener
import com.pravera.flutter_foreground_task.FlutterForegroundTaskStarter
import com.pravera.flutter_foreground_task.service.ForegroundService
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class SessionNotificationPlugin : FlutterPlugin, MethodChannel.MethodCallHandler,
    FlutterForegroundTaskLifecycleListener {
    private lateinit var context: Context
    private var notificationWhen = 0L
    private var mainEngineAttached = false
    private var backgroundEngineActive = false
    private var mainChannel: MethodChannel? = null
    private var mediaSession: MediaSession? = null
    private val audioManager by lazy { context.getSystemService(AudioManager::class.java) }
    private val volumeObserver = object : ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) {
            mainChannel?.invokeMethod("volumeChanged", systemVolume())
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        mainEngineAttached = true
        mainChannel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        context.contentResolver.registerContentObserver(
            Settings.System.CONTENT_URI,
            true,
            volumeObserver,
        )
        ForegroundService.addTaskLifecycleListener(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        mainEngineAttached = false
        mainChannel = null
        context.contentResolver.unregisterContentObserver(volumeObserver)
        if (!backgroundEngineActive) ForegroundService.removeTaskLifecycleListener(this)
    }

    override fun onEngineCreate(flutterEngine: FlutterEngine?) {
        backgroundEngineActive = true
        flutterEngine?.let { engine ->
            MethodChannel(
                engine.dartExecutor.binaryMessenger,
                CHANNEL,
            ).setMethodCallHandler(this)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "update" -> {
                    updateNotification(call)
                    result.success(null)
                }
                "getVersion" -> result.success(
                    context.packageManager.getPackageInfo(context.packageName, 0).versionName
                )
                "getVolume" -> result.success(systemVolume())
                "setVolume" -> {
                    setSystemVolume(call.argument<Int>("value") ?: 0)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("media_error", error.message, null)
        }
    }

    private fun systemVolume(): Int {
        val current = audioManager.getStreamVolume(AudioManager.STREAM_MUSIC)
        val maximum = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        return (current * 10.0 / maximum).roundToInt()
    }

    private fun setSystemVolume(value: Int) {
        val maximum = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val systemValue = (value.coerceIn(0, 10) * maximum / 10.0).roundToInt()
        audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, systemValue, 0)
    }

    private fun startMediaSession() {
        if (mediaSession != null) return
        mediaSession = MediaSession(context, "MeditationTimer").apply {
            setPlaybackToLocal(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            isActive = true
        }
        updateMediaSession(true)
    }

    private fun updateMediaSession(running: Boolean) {
        val state = if (running) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED
        mediaSession?.setPlaybackState(
            PlaybackState.Builder()
                .setState(state, PlaybackState.PLAYBACK_POSITION_UNKNOWN, 1.0f)
                .build(),
        )
    }

    private fun updateNotification(call: MethodCall) {
        val running = call.argument<Boolean>("running") ?: true
        val inPreparation = call.argument<Boolean>("inPreparation") ?: false
        val timerMilliseconds = call.argument<Number>("timerMilliseconds")?.toLong() ?: 0L
        val initialTime = call.argument<String>("initialTime") ?: "00:00"
        val hoursPrefix = call.argument<String>("hoursPrefix").orEmpty()
        val totalText = call.argument<String>("totalText") ?: "∞"
        val reset = call.argument<Boolean>("reset") ?: false

        updateMediaSession(running)
        if (reset || notificationWhen == 0L) notificationWhen = System.currentTimeMillis()
        val base = if (inPreparation) {
            SystemClock.elapsedRealtime() + timerMilliseconds
        } else {
            SystemClock.elapsedRealtime() - timerMilliseconds
        }

        val views = RemoteViews(context.packageName, R.layout.session_notification).apply {
            setTextViewText(R.id.notification_elapsed, initialTime)
            setTextViewText(R.id.notification_hours, hoursPrefix)
            setTextViewText(R.id.notification_total, " / $totalText")
            setImageViewResource(
                R.id.notification_toggle,
                if (running) R.drawable.ic_notification_pause else R.drawable.ic_notification_play,
            )
            setContentDescription(R.id.notification_toggle, if (running) "Pause" else "Play")
            setOnClickPendingIntent(R.id.notification_toggle, toggleIntent())
            setChronometerCountDown(R.id.notification_elapsed, inPreparation)
            setChronometer(R.id.notification_elapsed, base, null, running)
        }

        val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
        val contentIntent = PendingIntent.getActivity(
            context,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_praktikant)
            .setContentTitle("Meditation Timer")
            .setContentText("$initialTime / $totalText")
            .setCustomContentView(views)
            .setCustomBigContentView(views)
            .setContentIntent(contentIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setWhen(notificationWhen)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
                }
            }
            .build()

        NotificationManagerCompat.from(context).notify(SERVICE_ID, notification)
    }

    private fun toggleIntent(): PendingIntent {
        val intent = Intent("onNotificationButtonPressed").apply {
            setPackage(context.packageName)
            putExtra("intentData", "toggle")
        }
        return PendingIntent.getBroadcast(
            context,
            1,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    override fun onTaskStart(starter: FlutterForegroundTaskStarter) {
        startMediaSession()
    }

    override fun onTaskRepeatEvent() {}

    override fun onTaskDestroy() {
        notificationWhen = 0L
        backgroundEngineActive = false
        mediaSession?.release()
        mediaSession = null
        if (!mainEngineAttached) ForegroundService.removeTaskLifecycleListener(this)
    }

    override fun onEngineWillDestroy() {}

    companion object {
        private const val CHANNEL = "meditation_timer/session_notification"
        private const val CHANNEL_ID = "meditation_session"
        private const val SERVICE_ID = 1001
    }
}
