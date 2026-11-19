package com.aiclass.aiclass_pad

import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.util.DisplayMetrics
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var snapshot: DensitySnapshot? = null

    private var speech: SpeechChannel? = null

    override fun attachBaseContext(newBase: Context) {
        val metrics = newBase.resources.displayMetrics
        val stable = DisplayMetrics.DENSITY_DEVICE_STABLE
        val decision = DisplayDensity.decide(metrics.xdpi, metrics.ydpi, stable)
        snapshot = DensitySnapshot(
            xdpi = metrics.xdpi,
            ydpi = metrics.ydpi,
            stableDensityDpi = stable,
            systemDensityDpi = metrics.densityDpi,
            decision = decision,
        )
        Log.i(
            TAG,
            "xdpi=${metrics.xdpi} ydpi=${metrics.ydpi} stable=$stable system=${metrics.densityDpi} " +
                "-> ${decision.reason.code} densityDpi=${decision.densityDpi} ratio=${decision.ratio}",
        )
        if (!decision.applied) {
            super.attachBaseContext(newBase)
            return
        }
        val override = Configuration().apply { densityDpi = decision.densityDpi }
        super.attachBaseContext(newBase.createConfigurationContext(override))
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        Log.i(TAG, "config changed: densityDpi=${resources.displayMetrics.densityDpi}")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        speech?.dispose()
        speech = SpeechChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DISPLAY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "info" -> result.success(displayInfo())
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        speech?.dispose()
        speech = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun displayInfo(): Map<String, Any?>? {
        val s = snapshot ?: return null
        return mapOf(
            "model" to Build.MODEL,
            "xdpi" to s.xdpi.toDouble(),
            "ydpi" to s.ydpi.toDouble(),
            "stableDensityDpi" to s.stableDensityDpi,
            "systemDensityDpi" to s.systemDensityDpi,
            "appliedDensityDpi" to resources.displayMetrics.densityDpi,
            "ratio" to s.decision.ratio.toDouble(),
            "reason" to s.decision.reason.code,
        )
    }

    private data class DensitySnapshot(
        val xdpi: Float,
        val ydpi: Float,
        val stableDensityDpi: Int,
        val systemDensityDpi: Int,
        val decision: DisplayDensity.Decision,
    )

    private companion object {
        const val TAG = "AiClassDensity"
        const val DISPLAY_CHANNEL = "aiclass/display"
    }
}
