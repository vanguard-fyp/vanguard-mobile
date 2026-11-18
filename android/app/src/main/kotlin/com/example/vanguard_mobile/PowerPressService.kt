package com.example.vanguard_mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Starts an SOS when the power button is pressed [PRESSES] times quickly.
 *
 * Apps can't read the power button itself, so this counts the screen going
 * off and on: each press flips it. Very fast presses never reach the screen:
 * Android keeps them for its own gestures (a double press opens the camera,
 * and once Emergency SOS is counting it holds the screen as it is). So the
 * presses must be steady, about one a second, and [WINDOW_MS] allows for
 * that. Android's Emergency SOS uses 5 presses, so 3 stays clear of it. Runs only while the user has it switched on, with a
 * quiet ongoing notification as Android requires.
 */
class PowerPressService : Service() {
    private val presses = ArrayDeque<Long>()
    private var lastFired = 0L

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF ||
                intent.action == Intent.ACTION_SCREEN_ON
            ) {
                onPress()
            }
        }
    }

    private fun onPress() {
        val now = SystemClock.elapsedRealtime()
        if (now - lastFired < COOLDOWN_MS) return
        presses.addLast(now)
        while (presses.isNotEmpty() && now - presses.first() > WINDOW_MS) {
            presses.removeFirst()
        }
        Log.d(TAG, "screen toggled: ${presses.size} of $PRESSES")
        if (presses.size < PRESSES) return
        Log.i(TAG, "power-button SOS triggered")
        presses.clear()
        lastFired = now
        buzz()
        SosTrigger.raiseFromBackground(this)
    }

    private fun buzz() {
        val vibrator = getSystemService(Vibrator::class.java) ?: return
        vibrator.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 250, 120, 250), -1))
    }

    override fun onCreate() {
        super.onCreate()
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL,
                "Power button SOS",
                NotificationManager.IMPORTANCE_MIN,
            ),
        )
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val ongoing = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_vanguard)
            .setContentTitle("Power button SOS is on")
            .setContentText("Press power $PRESSES times, about 1 a second, to start an SOS")
            .setOngoing(true)
            .setSilent(true)
            .setContentIntent(open)
            .build()
        ServiceCompat.startForeground(
            this,
            ONGOING_ID,
            ongoing,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            } else {
                0
            },
        )
        Log.d(TAG, "power-button SOS listening")
        ContextCompat.registerReceiver(
            this,
            receiver,
            IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
            },
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!SosTrigger.isPowerPressOn(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    override fun onDestroy() {
        runCatching { unregisterReceiver(receiver) }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val PRESSES = 3
        const val TAG = "VanguardSOS"
        private const val WINDOW_MS = 6_000L
        private const val COOLDOWN_MS = 10_000L
        private const val CHANNEL = "power_press"
        private const val ONGOING_ID = 7100

        fun start(context: Context) {
            ContextCompat.startForegroundService(
                context,
                Intent(context, PowerPressService::class.java),
            )
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, PowerPressService::class.java))
        }
    }
}

/** Turns the power-button SOS back on after the phone restarts. */
class PowerPressBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        Log.d(PowerPressService.TAG, "boot: power-button SOS ${SosTrigger.isPowerPressOn(context)}")
        if (SosTrigger.isPowerPressOn(context)) {
            runCatching { PowerPressService.start(context) }
        }
    }
}
