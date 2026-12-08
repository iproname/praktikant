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
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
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
    private var mainEngineAttached = false
    private var backgroundEngineActive = false
    private var mainChannel: MethodChannel? = null
    private var mediaSession: MediaSession? = null
    private val audioManager by lazy { context.getSystemService(AudioManager::class.java) }
    private val doNotDisturbManager by lazy { DoNotDisturbManager(context) }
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
                "isDndAccessGranted" -> result.success(doNotDisturbManager.accessGranted())
                "openDndAccessSettings" -> {
                    doNotDisturbManager.openAccessSettings()
                    result.success(null)
                }
                "startDnd" -> result.success(
                    doNotDisturbManager.start(call.argument<Number>("endAt")?.toLong()),
                )
                "updateDnd" -> {
                    doNotDisturbManager.updateDeadline(call.argument<Number>("endAt")?.toLong())
                    result.success(null)
                }
                "stopDnd" -> {
                    doNotDisturbManager.restore()
                    result.success(null)
                }
                "sendFeedback" -> {
                    sendFeedback()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("media_error", error.message, null)
        }
    }

    private fun sendFeedback() {
        context.startActivity(
            Intent(Intent.ACTION_SENDTO).apply {
                data = Uri.fromParts("mailto", "ipro.name@gmail.com", null)
                putExtra(Intent.EXTRA_EMAIL, arrayOf("ipro.name@gmail.com"))
                putExtra(Intent.EXTRA_SUBJECT, "Praktikant - Meditation Timer")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            },
        )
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
        val text = call.argument<String>("text") ?: "Practice (∞)"
        val chronometerBase = call.argument<Number>("chronometerBase")?.toLong()

        updateMediaSession(running)
        val toggleAction = NotificationCompat.Action.Builder(
            if (running) R.drawable.ic_notification_pause else R.drawable.ic_notification_play,
            if (running) "Pause" else "Play",
            toggleIntent(),
        ).build()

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
            .setContentText(text)
            .setContentIntent(contentIntent)
            .addAction(toggleAction)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(chronometerBase != null)
            .setWhen(chronometerBase ?: System.currentTimeMillis())
            .setUsesChronometer(chronometerBase != null)
            .setDeleteIntent(dismissedIntent())
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
                }
            }
            .build()
            .apply {
                if (chronometerBase != null && inPreparation && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    extras.putBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN, true)
                }
            }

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

    private fun dismissedIntent(): PendingIntent {
        val intent = Intent("onNotificationDismissed").apply {
            setPackage(context.packageName)
        }
        return PendingIntent.getBroadcast(
            context,
            2,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    override fun onTaskStart(starter: FlutterForegroundTaskStarter) {
        startMediaSession()
    }

    override fun onTaskRepeatEvent() {}

    override fun onTaskDestroy() {
        backgroundEngineActive = false
        try {
            doNotDisturbManager.restore()
        } catch (error: Exception) {
            android.util.Log.w("MeditationTimer", "Could not restore Do Not Disturb", error)
        }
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
