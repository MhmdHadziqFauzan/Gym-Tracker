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
 * A foreground service, because phones such as the owner's (Infinix, XOS)
 * freeze an app that is not on screen: a scheduled notification then never
 * showed up while another app was open. While resting it shows the countdown (a
 * Live Update on Android 16+); at the end it pops up "Rest over" on top of
 * whatever is open: as [RestPopup] when the owner allowed it, another app is
 * open and that app does not hide it, else as a notification. An exact alarm does the same if the process
 * was killed.
 *
 * Everything runs on the main thread.
 */
class RestService : Service() {
    private data class Rest(val endsAt: Long, val next: String)

    private val handler = Handler(Looper.getMainLooper())
    private var wakeLock: PowerManager.WakeLock? = null
    private var lastStartId = 0

    /** On screen now, with the notification that belongs to it. */
    private var popup: RestPopup? = null
    private var alert: Notification? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStartId = startId
        val sent = Rest(
            intent?.getLongExtra(ENDS_AT, 0) ?: 0,
            intent?.getStringExtra(NEXT) ?: "next set",
        )
        // The alarm of the rest that just popped up: nothing left to do.
        if (intent?.action == FINISH && rest == null && popup != null) {
            alert?.let { foreground(DONE_ID, it) } ?: showCountdown(sent)
            return START_NOT_STICKY
        }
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
        popup?.remove()
        popup = null
        alert = null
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
        handler.removeCallbacksAndMessages(null)
        val late = System.currentTimeMillis() - done.endsAt
        val why = whyNoPopUp()
        if (why != null) return announce(done, why, late)
        val card = RestPopup(
            this,
            done.next,
            onSeen = { seen ->
                if (seen) {
                    remember("card", late)
                    // Stays a foreground service until the card is gone, else
                    // the phone may freeze the app and leave it standing.
                    val shown = doneNotification(DONE_POPUP_CHANNEL, done).build()
                    alert = shown
                    foreground(DONE_ID, shown)
                } else {
                    announce(done, "hidden", late)
                }
            },
            onTap = { packageManager.getLaunchIntentForPackage(packageName)?.let(::startActivity) },
            onGone = {
                popup = null
                // The notification stays in the shade.
                if (rest == null) close(keep = true)
            },
        )
        if (!card.show()) return announce(done, "refused", late)
        popup = card
    }

    /**
     * As a notification that Android itself pops up. While the phone is in use
     * it is marked like an alarm: a full-screen intent then stays a pop-up, on
     * top of every app.
     */
    private fun announce(done: Rest, why: String, late: Long) {
        remember(why, late)
        close()
        val shown = doneNotification(DONE_CHANNEL, done)
        if (why == "hidden" || why == "refused" || why == "permission") {
            shown.setFullScreenIntent(openApp(), true)
        }
        getSystemService(NotificationManager::class.java).notify(DONE_ID, shown.build())
    }

    private fun doneNotification(channel: String, done: Rest) =
        NotificationCompat.Builder(this, channel)
            .setSmallIcon(R.drawable.ic_rest_timer)
            .setColor(LIME)
            .setContentTitle("Rest over")
            .setContentText("Time to go: ${done.next}")
            .setContentIntent(openApp())
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

    /** `null` when another app is open and the phone is in use. */
    private fun whyNoPopUp(): String? = when {
        MainActivity.visible -> "open"
        !getSystemService(PowerManager::class.java).isInteractive -> "screen"
        getSystemService(KeyguardManager::class.java).isKeyguardLocked -> "screen"
        !RestPopup.allowed(this) -> "permission"
        else -> null
    }

    /** For the check in Settings: what happened, and how late. */
    private fun remember(what: String, lateMs: Long) =
        getSharedPreferences("rest", Context.MODE_PRIVATE).edit()
            .putString("last", "$what ${lateMs.coerceAtLeast(0) / 1000}")
            .apply()

    /** [keep] leaves the shown notification behind. */
    private fun close(keep: Boolean = false) {
        popup?.remove()
        popup = null
        alert = null
        handler.removeCallbacksAndMessages(null)
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
        ServiceCompat.stopForeground(
            this,
            if (keep) ServiceCompat.STOP_FOREGROUND_DETACH else ServiceCompat.STOP_FOREGROUND_REMOVE,
        )
        // Not when another start is already on its way.
        stopSelf(lastStartId)
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        popup?.remove()
        popup = null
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

    private fun openApp(): PendingIntent? =
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(
                this, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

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

        /** Sound without a second pop-up below [RestPopup]. */
        private const val DONE_POPUP_CHANNEL = "rest_done_popup"

        /** Same as `restAddSeconds` in Dart. */
        private const val ADD_SECONDS = 30
        private const val LIME = 0xFFCCFF00.toInt()

        private var instance: RestService? = null
        private var rest: Rest? = null

        /** End of the last rest that is over; its alarm may still arrive. */
        private var lastEnded = 0L

        /** A button changed the rest: the new end, or `null` when skipped. */
        var onChanged: ((Long?) -> Unit)? = null

        /** "card 0": how the last rest was announced, and seconds too late. */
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
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, wanted.endsAt, done)
            } catch (e: SecurityException) {
                Log.w("RestService", "No exact alarms", e)
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, wanted.endsAt, done)
            }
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
            manager.createNotificationChannel(
                NotificationChannel(
                    DONE_POPUP_CHANNEL,
                    "Rest over, over other apps",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Sound of the pop-up over other apps"
                    enableVibration(true)
                },
            )
        }
    }
}
