package com.gymtracker

import android.animation.TimeInterpolator
import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.window.TrustedPresentationThresholds
import android.view.animation.OvershootInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.annotation.RequiresApi
import java.util.function.Consumer
import kotlin.math.abs

/**
 * "Rest over" drawn over whatever app is open. The owner's phone (Infinix,
 * XOS) does not pop up the notification outside the app, so this does not
 * depend on it. Needs "Display over other apps". A tap opens the app, a swipe
 * up or [SHOW_MS] closes it.
 *
 * Apps may tell Android to hide such windows (YouTube, Settings and file
 * managers do). Adding one still succeeds then, so [onSeen] reports whether it
 * really is on screen.
 */
class RestPopup(
    private val context: Context,
    private val next: String,
    private val onSeen: (Boolean) -> Unit,
    private val onTap: () -> Unit,
    private val onGone: () -> Unit,
) {
    private val windows = context.getSystemService(WindowManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private var root: FrameLayout? = null
    private var presented: Consumer<Boolean>? = null

    /** False when the phone refuses the window. */
    fun show(): Boolean {
        val card = card()
        val window = FrameLayout(context).apply {
            setPadding(dp(12), dp(8), dp(12), dp(16))
            clipToPadding = false
            addView(card)
        }
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP
            title = "Rest over"
        }
        try {
            windows.addView(window, params)
        } catch (e: Exception) {
            Log.w("RestPopup", "Not shown", e)
            return false
        }
        root = window
        card.translationY = -dp(140).toFloat()
        card.alpha = 0f
        move(card, 0f, 1f, 420, OvershootInterpolator(1.1f))
        handler.postDelayed({ leave(card) }, SHOW_MS)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            watch(window)
        } else {
            // No way to know.
            handler.post { onSeen(true) }
        }
        return true
    }

    /** Calls [onSeen] once: as soon as it is on screen, or after [SEEN_MS]. */
    @RequiresApi(Build.VERSION_CODES.VANILLA_ICE_CREAM)
    private fun watch(window: View) {
        var told = false
        val tell = { seen: Boolean ->
            if (!told && root != null) {
                told = true
                onSeen(seen)
            }
        }
        val listener = Consumer<Boolean> { if (it) tell(true) }
        presented = listener
        window.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) = windows.registerTrustedPresentationListener(
                v.windowToken,
                TrustedPresentationThresholds(0.5f, 0.5f, 100),
                context.mainExecutor,
                listener,
            )

            override fun onViewDetachedFromWindow(v: View) = Unit
        })
        handler.postDelayed({ tell(false) }, SEEN_MS)
    }

    /** Takes the window away at once, without [onGone]. */
    fun remove() {
        handler.removeCallbacksAndMessages(null)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            presented?.let(windows::unregisterTrustedPresentationListener)
        }
        presented = null
        root?.let {
            try {
                windows.removeViewImmediate(it)
            } catch (e: Exception) {
                Log.w("RestPopup", "Already gone", e)
            }
        }
        root = null
    }

    private fun leave(card: View) {
        if (root == null) return
        handler.removeCallbacksAndMessages(null)
        move(card, -dp(140).toFloat(), 0f, 220, null)
        // Not the end of the animation: that never comes with animations off.
        handler.postDelayed({
            remove()
            onGone()
        }, 240)
    }

    private fun move(card: View, y: Float, alpha: Float, ms: Long, curve: TimeInterpolator?) {
        card.animate().translationY(y).alpha(alpha).setDuration(ms).setInterpolator(curve).start()
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun card(): View {
        val icon = ImageView(context).apply {
            setImageResource(R.drawable.ic_rest_timer)
            setColorFilter(INK)
            setPadding(dp(9), dp(9), dp(9), dp(9))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(LIME)
            }
        }
        val words = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            addView(line("Rest over", 16f, Color.WHITE, Typeface.DEFAULT_BOLD))
            addView(line("Time to go: $next", 13f, GREY, Typeface.DEFAULT))
        }
        val card = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(12), dp(16), dp(12))
            elevation = dp(8).toFloat()
            contentDescription = "Rest over. Time to go: $next"
            background = GradientDrawable().apply {
                cornerRadius = dp(24).toFloat()
                setColor(CARD)
                setStroke(dp(1), LINE)
            }
            addView(icon, LinearLayout.LayoutParams(dp(42), dp(42)))
            addView(
                words,
                LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                    .apply { marginStart = dp(12) },
            )
            addView(line("Open", 14f, LIME, Typeface.DEFAULT_BOLD))
        }
        card.setOnClickListener {
            onTap()
            leave(card)
        }
        var from = 0f
        card.setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> from = event.rawY
                MotionEvent.ACTION_MOVE ->
                    view.translationY = (event.rawY - from).coerceAtMost(0f)
                MotionEvent.ACTION_UP -> {
                    val moved = event.rawY - from
                    when {
                        moved < -dp(24) -> leave(view)
                        abs(moved) < dp(10) -> view.performClick()
                        else -> move(view, 0f, 1f, 180, null)
                    }
                }
                MotionEvent.ACTION_CANCEL -> move(view, 0f, 1f, 180, null)
            }
            true
        }
        return card
    }

    private fun line(words: String, size: Float, color: Int, face: Typeface) =
        TextView(context).apply {
            text = words
            setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
            setTextColor(color)
            typeface = face
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
        }

    private fun dp(value: Int) = (value * context.resources.displayMetrics.density).toInt()

    companion object {
        private const val SHOW_MS = 8_000L
        private const val SEEN_MS = 1_200L
        private const val LIME = 0xFFCCFF00.toInt()
        private const val INK = 0xFF0A0A0A.toInt()
        private const val CARD = 0xFF181B21.toInt()
        private const val LINE = 0xFF2F3540.toInt()
        private const val GREY = 0xFF9CA3AF.toInt()

        fun allowed(context: Context) = Settings.canDrawOverlays(context)
    }
}
