package com.aiclass.aiclass_pad

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

internal object DisplayDensity {
    private const val BASELINE_DPI = 160f

    const val TARGET_DP_PER_INCH = 132f

    const val MIN_RATIO = 0.8f
    const val MAX_RATIO = 1f

    const val MIN_PPI = 100f
    const val MAX_PPI = 600f

    const val MAX_AXIS_DIFF = 0.1f

    enum class Reason(val code: String) {
        Applied("applied"),

        NotNeeded("not_needed"),

        Untrusted("untrusted"),
    }

    data class Decision(val densityDpi: Int, val ratio: Float, val reason: Reason) {
        val applied: Boolean get() = reason == Reason.Applied
    }

    fun decide(xdpi: Float, ydpi: Float, stableDensityDpi: Int): Decision {
        if (stableDensityDpi <= 0 || !trusted(xdpi, ydpi)) {
            return Decision(stableDensityDpi, 1f, Reason.Untrusted)
        }
        val ppi = (xdpi + ydpi) / 2f
        val target = ppi * BASELINE_DPI / TARGET_DP_PER_INCH
        val ratio = (target / stableDensityDpi).coerceIn(MIN_RATIO, MAX_RATIO)
        val dpi = (stableDensityDpi * ratio).roundToInt()
        return if (dpi >= stableDensityDpi) {
            Decision(stableDensityDpi, 1f, Reason.NotNeeded)
        } else {
            Decision(dpi, dpi.toFloat() / stableDensityDpi, Reason.Applied)
        }
    }

    private fun trusted(xdpi: Float, ydpi: Float): Boolean {
        if (!xdpi.isFinite() || !ydpi.isFinite()) return false
        if (xdpi !in MIN_PPI..MAX_PPI || ydpi !in MIN_PPI..MAX_PPI) return false
        return abs(xdpi - ydpi) / max(xdpi, ydpi) <= MAX_AXIS_DIFF
    }
}
