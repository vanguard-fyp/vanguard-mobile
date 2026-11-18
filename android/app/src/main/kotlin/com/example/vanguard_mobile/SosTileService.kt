package com.example.vanguard_mobile

import android.annotation.SuppressLint
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * "Vanguard SOS" in the Quick Settings panel. A tap opens the app on the SOS
 * countdown, even from the lock screen; the countdown can still be cancelled.
 */
class SosTileService : TileService() {
    override fun onStartListening() {
        qsTile?.apply {
            state = Tile.STATE_INACTIVE
            label = "Vanguard SOS"
            updateTile()
        }
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    override fun onClick() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(SosTrigger.sosPendingIntent(this))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(SosTrigger.sosIntent(this))
        }
    }
}
