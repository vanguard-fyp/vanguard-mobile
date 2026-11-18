package com.example.vanguard_mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat

/**
 * Opens the app on the SOS countdown from outside it: the power-button
 * presses ([PowerPressService]) and the Quick Settings tile ([SosTileService]).
 * The countdown itself runs in Flutter and can still be cancelled there.
 */
object SosTrigger {
    const val ACTION_SOS = "com.vanguard.action.SOS"

    private const val PREFS = "vanguard_sos"
    private const val KEY_POWER = "power_press_on"
    private const val ALERT_CHANNEL = "sos_trigger"
    private const val ALERT_ID = 7101

    fun sosIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java).apply {
            action = ACTION_SOS
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP,
            )
        }

    fun sosPendingIntent(context: Context): PendingIntent =
        PendingIntent.getActivity(
            context,
            ALERT_ID,
            sosIntent(context),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    /**
     * From a background service Android won't open an activity directly, so
     * this posts a full-screen alert: on a locked or dark screen it opens the
     * app at once; on an unlocked phone it shows as a banner to tap.
     */
    fun raiseFromBackground(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        android.util.Log.d(
            PowerPressService.TAG,
            "alert: notifications=${nm.areNotificationsEnabled()} fullScreen=${canOpenOverLock(context)}",
        )
        nm.createNotificationChannel(
            NotificationChannel(
                ALERT_CHANNEL,
                "SOS from power button",
                NotificationManager.IMPORTANCE_HIGH,
            ),
        )
        val pending = sosPendingIntent(context)
        val alert = NotificationCompat.Builder(context, ALERT_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_vanguard)
            .setContentTitle("SOS starting")
            .setContentText("Tap to open Vanguard. You can still cancel.")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setAutoCancel(true)
            .setTimeoutAfter(60_000)
            .setContentIntent(pending)
            .setFullScreenIntent(pending, true)
            .build()
        nm.notify(ALERT_ID, alert)
    }

    /**
     * Whether the alert may open the app over the lock screen. Android 14+
     * lets the user (or the Play Store) take this away.
     */
    fun canOpenOverLock(context: Context): Boolean {
        val nm = context.getSystemService(NotificationManager::class.java)
        if (!nm.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
            nm.canUseFullScreenIntent()
    }

    /** Opens the screen where the user allows that. */
    fun openOverLockSettings(context: Context) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
            context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
        ) {
            Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:${context.packageName}"))
        } else {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        }
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    fun clearAlert(context: Context) {
        context.getSystemService(NotificationManager::class.java).cancel(ALERT_ID)
    }

    fun isPowerPressOn(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY_POWER, false)

    fun setPowerPressOn(context: Context, on: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_POWER, on).apply()
        if (on) PowerPressService.start(context) else PowerPressService.stop(context)
    }
}
