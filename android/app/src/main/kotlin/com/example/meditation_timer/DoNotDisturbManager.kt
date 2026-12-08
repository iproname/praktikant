package com.example.meditation_timer

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings

class DoNotDisturbManager(private val context: Context) {
    private val notificationManager = context.getSystemService(NotificationManager::class.java)
    private val alarmManager = context.getSystemService(AlarmManager::class.java)
    private val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    fun accessGranted(): Boolean = notificationManager.isNotificationPolicyAccessGranted

    fun openAccessSettings() {
        context.startActivity(
            Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            },
        )
    }

    fun start(endAt: Long?): Boolean {
        if (!accessGranted()) return false
        if (!preferences.getBoolean(KEY_ACTIVE, false)) {
            val previous = notificationManager.currentInterruptionFilter
            if (previous != NotificationManager.INTERRUPTION_FILTER_ALL) return true
            preferences.edit()
                .putBoolean(KEY_ACTIVE, true)
                .putInt(KEY_PREVIOUS_FILTER, previous)
                .commit()
            try {
                notificationManager.setInterruptionFilter(
                    NotificationManager.INTERRUPTION_FILTER_ALARMS,
                )
            } catch (error: Exception) {
                preferences.edit().clear().commit()
                throw error
            }
        }
        scheduleRestore(endAt)
        return true
    }

    fun updateDeadline(endAt: Long?) {
        if (preferences.getBoolean(KEY_ACTIVE, false)) scheduleRestore(endAt)
    }

    fun restore() {
        if (!preferences.getBoolean(KEY_ACTIVE, false)) {
            cancelRestore()
            return
        }
        if (!accessGranted()) return
        val previous = preferences.getInt(
            KEY_PREVIOUS_FILTER,
            NotificationManager.INTERRUPTION_FILTER_ALL,
        )
        if (notificationManager.currentInterruptionFilter ==
            NotificationManager.INTERRUPTION_FILTER_ALARMS
        ) {
            notificationManager.setInterruptionFilter(previous)
        }
        preferences.edit().clear().commit()
        cancelRestore()
    }

    private fun scheduleRestore(endAt: Long?) {
        if (endAt == null) {
            cancelRestore()
            return
        }
        if (endAt <= System.currentTimeMillis()) {
            restore()
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()) {
            alarmManager.setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                endAt,
                restoreIntent(),
            )
        } else {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                endAt,
                restoreIntent(),
            )
        }
    }

    private fun cancelRestore() {
        alarmManager.cancel(restoreIntent())
    }

    private fun restoreIntent(): PendingIntent = PendingIntent.getBroadcast(
        context,
        REQUEST_CODE,
        Intent(context, DoNotDisturbRestoreReceiver::class.java).apply {
            action = ACTION_RESTORE
        },
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        const val ACTION_RESTORE = "com.example.meditation_timer.RESTORE_DND"
        private const val PREFERENCES = "meditation_timer_dnd"
        private const val KEY_ACTIVE = "active"
        private const val KEY_PREVIOUS_FILTER = "previous_filter"
        private const val REQUEST_CODE = 1002
    }
}

class DoNotDisturbRestoreReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == DoNotDisturbManager.ACTION_RESTORE ||
            intent.action == Intent.ACTION_BOOT_COMPLETED
        ) {
            DoNotDisturbManager(context.applicationContext).restore()
        }
    }
}
