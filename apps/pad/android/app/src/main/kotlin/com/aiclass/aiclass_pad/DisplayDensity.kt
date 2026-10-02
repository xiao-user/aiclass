package com.aiclass.aiclass_pad

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * 界面密度归一：让 1 个逻辑像素（dp）在不同安卓设备上的实际大小接近 iPad 的 1 pt（1/132 英寸）。
 *
 * 安卓的 dp 由厂商决定：华为 BZT3-AL00 的面板约 224 ppi，系统却按 320 dpi 上报，1 dp 是 1/112 英寸，
 * 同一个界面比 iPad 上大 18%。Flutter 的像素比取自 Activity 的 density，所以 [MainActivity] 按这里的
 * 决定给 Activity 换一个 density，整个 App 的大小就跟着变，页面代码不用改。
 *
 * 规则见 docs/product/02-pad-experience.md 第 3.3 节。这里只放纯计算，不依赖 Android API，方便单元测试。
 */
internal object DisplayDensity {
    /** 安卓 dp 的定义：160 dpi 时 1 dp = 1 px。 */
    private const val BASELINE_DPI = 160f

    /** 目标：每英寸 132 个 dp，和 iPad 一样（264 ppi、2 倍）。 */
    const val TARGET_DP_PER_INCH = 132f

    /** 相对出厂密度的系数范围：只缩小（不超过 1），最多缩小到 0.8。 */
    const val MIN_RATIO = 0.8f
    const val MAX_RATIO = 1f

    /** 设备报告的 ppi 在这个范围内才可信。 */
    const val MIN_PPI = 100f
    const val MAX_PPI = 600f

    /** 横、竖方向的 ppi 相差超过这个比例，说明数据有问题。 */
    const val MAX_AXIS_DIFF = 0.1f

    /** 决策原因。[code] 会原样上报到 `display_metrics` 事件，不要随意改。 */
    enum class Reason(val code: String) {
        /** 已调整。 */
        Applied("applied"),

        /** 本来就不比 iPad 大，保持原样。 */
        NotNeeded("not_needed"),

        /** 设备报告的 ppi（或出厂密度）不可信，保持原样。 */
        Untrusted("untrusted"),
    }

    /**
     * @property densityDpi 应该使用的 densityDpi（不调整时等于出厂密度）
     * @property ratio 应用的密度 ÷ 出厂密度
     */
    data class Decision(val densityDpi: Int, val ratio: Float, val reason: Reason) {
        val applied: Boolean get() = reason == Reason.Applied
    }

    /**
     * @param xdpi 面板横向的真实 ppi（`DisplayMetrics.xdpi`）
     * @param ydpi 面板纵向的真实 ppi
     * @param stableDensityDpi 出厂密度，不受用户在系统里调"显示大小"的影响
     *   （`DisplayMetrics.DENSITY_DEVICE_STABLE`）
     */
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
