package com.gymtracker

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * The rest between sets, outside the app (spec 8.2).
 *
 * A foreground service shows the countdown (a Live Update on Android 16+) and
 * rings at the end. The owner's phone (Infinix, XOS) still freezes the app about
 * 5 seconds after another one was opened, so the end is also set as an alarm
 * clock ([AlarmManager.setAlarmClock]): the strongest wake-up Android has, the
 * one for alarm apps. "Rest over" is one notification that pops up on top of
 * whatever is open.
 *
 * Everything runs on the main thread.
 */
class RestService : Service() {
    private data class Rest(val endsAt: Long, val next: String)

    private val handler = Handler(Looper.getMainLooper())
    private var wakeLock: PowerManager.WakeLock? = null
    private var lastStartId = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStartId = startId
        val sent = Rest(
            intent?.getLongExtra(ENDS_AT, 0) ?: 0,
            intent?.getStringExtra(NEXT) ?: "next set",
        )
        // Required within seconds of every start, also when it ends right away.
        showCountdown(rest ?: sent)
        when (intent?.action) {
            START -> if (rest == null) close() else run()
            FINISH -> {
                // Late alarms of a rest that was extended, skipped or is over.
                val stale = rest?.let { it.endsAt != sent.endsAt } ?: (sent.endsAt <= lastEnded)
                if (!stale) finish(sent) else if (rest == null) close()
            }
            ADD -> {
                val base = maxOf(rest?.endsAt ?: sent.endsAt, System.currentTimeMillis())
                val longer = Rest(base + ADD_SECONDS * 1000L, rest?.next ?: sent.next)
                rest = longer
                setAlarm(this, longer)
                showCountdown(longer)
                run()
                onChanged?.invoke(longer.endsAt)
            }
            else -> {
                end(this)
                close()
                onChanged?.invoke(null)
            }
        }
        return START_NOT_STICKY
    }

    /** Waits for the end of the current rest, also with the screen off. */
    private fun run() {
        val now = rest ?: return
        val left = (now.endsAt - System.currentTimeMillis()).coerceAtLeast(0)
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ finish(now) }, left)
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "gymtracker:rest")
            .apply { acquire(left + 5_000) }
    }

    private fun finish(done: Rest) {
        end(this)
        val inUse = getSystemService(PowerManager::class.java).isInteractive &&
            !getSystemService(KeyguardManager::class.java).isKeyguardLocked
        val where = when {
            MainActivity.visible -> "open"
            inUse -> "sent"
            else -> "screen"
        }
        remember(where, System.currentTimeMillis() - done.endsAt)
        close()
        val alert = NotificationCompat.Builder(this, DONE_CHANNEL)
            .setSmallIcon(R.drawable.ic_rest_timer)
            .setColor(LIME)
            .setContentTitle("Rest over")
            .setContentText("Time to go: ${done.next}")
            .setContentIntent(openWorkout())
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
        // Like an alarm: while the phone is in use this stays a pop-up, on top
        // of every app. Not on the lock screen, where it would open the app.
        if (where == "sent") alert.setFullScreenIntent(openWorkout(), true)
        getSystemService(NotificationManager::class.java).notify(DONE_ID, alert.build())
    }

    /** For the check in Settings: what happened, and how late. */
    private fun remember(what: String, lateMs: Long) =
        getSharedPreferences("rest", Context.MODE_PRIVATE).edit()
            .putString("last", "$what ${lateMs.coerceAtLeast(0) / 1000}")
            .apply()

    private fun close() {
        handler.removeCallbacksAndMessages(null)
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        // Not when another start is already on its way.
        stopSelf(lastStartId)
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        wakeLock?.takeIf { it.isHeld }?.release()
        if (instance === this) instance = null
        super.onDestroy()
    }

    /** Silent; the chip counts down by itself from `when`. */
    private fun showCountdown(shown: Rest) {
        createChannels(this)
        val countdown = NotificationCompat.Builder(this, COUNTDOWN_CHANNEL)
            .setSmallIcon(R.drawable.ic_rest_timer)
            .setColor(LIME)
            .setContentTitle("Rest")
            .setContentText("Next: ${shown.next}")
            .setContentIntent(openApp())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_STOPWATCH)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setShowWhen(true)
            .setWhen(shown.endsAt)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .setRequestPromotedOngoing(true)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .addAction(0, "+$ADD_SECONDS s", button(ADD, shown))
            .addAction(0, "Skip rest", button(SKIP, shown))
            .build()
        foreground(COUNTDOWN_ID, countdown)
    }

    private fun foreground(id: Int, shown: Notification) {
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
        } else {
            0
        }
        ServiceCompat.startForeground(this, id, shown, type)
    }

    private fun button(action: String, shown: Rest) = pending(this, action, shown)

    private fun openApp() = openApp(this)

    /** "Rest over" leads to the training page, not just to the app. */
    private fun openWorkout(): PendingIntent = PendingIntent.getActivity(
        this,
        1,
        Intent(this, MainActivity::class.java)
            .setAction(MainActivity.OPEN_WORKOUT)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    companion object {
        private const val START = "com.gymtracker.rest.START"
        private const val FINISH = "com.gymtracker.rest.FINISH"
        private const val ADD = "com.gymtracker.rest.ADD"
        private const val SKIP = "com.gymtracker.rest.SKIP"
        private const val ENDS_AT = "endsAt"
        private const val NEXT = "next"

        // The IDs and channels of the versions before 1.1.3, so the sound and
        // pop-up settings on the phone stay.
        private const val COUNTDOWN_ID = 1
        private const val DONE_ID = 2
        private const val COUNTDOWN_CHANNEL = "rest_countdown"
        private const val DONE_CHANNEL = "rest_done"

        /** Of 1.1.7-1.1.9. */
        private const val OLD_POPUP_CHANNEL = "rest_done_popup"

        /** Same as `restAddSeconds` in Dart. */
        private const val ADD_SECONDS = 30
        private const val LIME = 0xFFCCFF00.toInt()

        private var instance: RestService? = null
        private var rest: Rest? = null

        /** End of the last rest that is over; its alarm may still arrive. */
        private var lastEnded = 0L

        /** A button changed the rest: the new end, or `null` when skipped. */
        var onChanged: ((Long?) -> Unit)? = null

        /** "sent 0": how the last rest was announced, and seconds too late. */
        fun lastAlert(context: Context): String? =
            context.getSharedPreferences("rest", Context.MODE_PRIVATE).getString("last", null)

        /** Starts a rest, or moves the end of the running one. */
        fun start(context: Context, endsAt: Long, next: String) {
            val wanted = Rest(endsAt, next)
            rest = wanted
            context.getSystemService(NotificationManager::class.java).cancel(DONE_ID)
            // First: it still rings when the service may not start.
            setAlarm(context, wanted)
            ContextCompat.startForegroundService(context, intent(context, START, wanted))
        }

        /** Skipped in the app. */
        fun stop(context: Context) {
            end(context)
            // Not running yet: the pending start sees that the rest is gone.
            instance?.close()
            context.getSystemService(NotificationManager::class.java).cancel(DONE_ID)
        }

        private fun end(context: Context) {
            rest?.let { lastEnded = maxOf(lastEnded, it.endsAt) }
            rest = null
            context.getSystemService(AlarmManager::class.java)
                .cancel(pending(context, FINISH, Rest(0, "")))
        }

        private fun setAlarm(context: Context, wanted: Rest) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val done = pending(context, FINISH, wanted)
            try {
                alarms.setAlarmClock(
                    AlarmManager.AlarmClockInfo(wanted.endsAt, openApp(context)),
                    done,
                )
            } catch (e: SecurityException) {
                Log.w("RestService", "No exact alarms", e)
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, wanted.endsAt, done)
            }
        }

        private fun openApp(context: Context): PendingIntent? =
            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                PendingIntent.getActivity(
                    context, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            }

        private fun intent(context: Context, action: String, sent: Rest) =
            Intent(context, RestService::class.java)
                .setAction(action)
                .putExtra(ENDS_AT, sent.endsAt)
                .putExtra(NEXT, sent.next)

        private fun pending(context: Context, action: String, sent: Rest): PendingIntent {
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val intent = intent(context, action, sent)
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                PendingIntent.getForegroundService(context, 0, intent, flags)
            } else {
                PendingIntent.getService(context, 0, intent, flags)
            }
        }

        private fun createChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(
                NotificationChannel(
                    COUNTDOWN_CHANNEL, "Rest timer", NotificationManager.IMPORTANCE_LOW,
                ).apply { description = "Rest countdown between sets" },
            )
            manager.createNotificationChannel(
                NotificationChannel(
                    DONE_CHANNEL, "Rest over", NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Alerts when your rest time is up"
                    enableVibration(true)
                },
            )
            manager.deleteNotificationChannel(OLD_POPUP_CHANNEL)
        }
    }
}
