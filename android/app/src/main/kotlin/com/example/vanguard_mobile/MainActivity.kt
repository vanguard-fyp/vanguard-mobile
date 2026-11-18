package com.example.vanguard_mobile

import android.app.StatusBarManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** An SOS launch that Flutter hasn't picked up yet. */
    private var pendingSos = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handle(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
        if (pendingSos) {
            channel?.invokeMethod("sos", null)
            pendingSos = false
        }
    }

    private fun handle(intent: Intent?) {
        if (intent?.action != SosTrigger.ACTION_SOS) return
        intent.action = Intent.ACTION_MAIN // handled: don't fire again on recreate
        pendingSos = true
        SosTrigger.clearAlert(this)
        // Show over the lock screen and wake it, so the countdown is visible.
        setShowWhenLocked(true)
        setTurnScreenOn(true)
    }

    override fun onStop() {
        super.onStop()
        // Only an SOS launch shows over the lock screen; afterwards the app
        // stays behind the lock like any other.
        setShowWhenLocked(false)
        setTurnScreenOn(false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vanguard/sos_trigger")
            .apply {
                setMethodCallHandler { call, result ->
                    when (call.method) {
                        "takeLaunch" -> {
                            result.success(pendingSos)
                            pendingSos = false
                        }
                        "powerPressOn" -> result.success(SosTrigger.isPowerPressOn(this@MainActivity))
                        "setPowerPress" -> {
                            val on = call.arguments as? Boolean ?: false
                            runCatching { SosTrigger.setPowerPressOn(this@MainActivity, on) }
                                .onSuccess { result.success(on) }
                                .onFailure { result.error("start_failed", it.message, null) }
                        }
                        "addTile" -> addTile(result)
                        "canOpenOverLock" -> result.success(SosTrigger.canOpenOverLock(this@MainActivity))
                        "openOverLockSettings" -> {
                            runCatching { SosTrigger.openOverLockSettings(this@MainActivity) }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
            }
    }

    /** Asks Android to add the SOS tile to Quick Settings (Android 13+). */
    private fun addTile(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success("manual")
            return
        }
        val sbm = getSystemService(StatusBarManager::class.java)
        sbm.requestAddTileService(
            ComponentName(this, SosTileService::class.java),
            "Vanguard SOS",
            Icon.createWithResource(this, R.drawable.ic_stat_vanguard),
            mainExecutor,
        ) { code ->
            result.success(
                when (code) {
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED,
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED,
                    -> "added"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> "declined"
                    else -> "manual"
                },
            )
        }
    }
}
