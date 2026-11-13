package com.aiclass.aiclass_pad

import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.util.DisplayMetrics
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * 启动时按面板的真实 ppi 调整 Activity 的 density，让各设备上 1 dp 的实际大小接近 iPad
 * （规则见 [DisplayDensity]、docs/product/02-pad-experience.md 第 3.3 节）。
 *
 * Flutter 的像素比取自 Activity 资源的 density（`FlutterView`），原生手写视图用的也是同一个 Activity
 * 的 density，所以这里改一处，Dart 代码、令牌、手写画布都不用动。
 */
class MainActivity : FlutterActivity() {
    private var snapshot: DensitySnapshot? = null

    /** 板书讲解的语音（[SpeechChannel]）；引擎拆掉时一起释放。 */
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
        // 只覆盖 densityDpi：其他配置（尺寸、方向、字体大小）继续跟随系统，旋转和分屏时才不会被写死
        val override = Configuration().apply { densityDpi = decision.densityDpi }
        super.attachBaseContext(newBase.createConfigurationContext(override))
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        // 旋转、分屏后 density 应该保持不变；日志用来在真机上核对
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

    /** 给 Dart 上报用：机型、真实 ppi、出厂 / 系统 / 实际应用的 density 与决策。 */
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
