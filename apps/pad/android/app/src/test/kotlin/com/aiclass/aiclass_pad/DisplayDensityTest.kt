package com.aiclass.aiclass_pad

import com.aiclass.aiclass_pad.DisplayDensity.Reason
import kotlin.math.hypot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DisplayDensityTest {
    /** 1 dp 的实际大小（毫米）：density 倍数 × 每像素的毫米数。 */
    private fun mmPerDp(ppi: Float, densityDpi: Int) = densityDpi / 160f * 25.4f / ppi

    private fun diagonalPpi(longPx: Int, shortPx: Int, inches: Float) = hypot(longPx.toFloat(), shortPx.toFloat()) / inches

    private val ipadMmPerDp = 25.4f / 132f // 0.1924

    @Test
    fun huaweiMediaPadC5_isShrunkToMatchIpad() {
        // 真机实测（adb dumpsys display）：224.117 × 224.778 dpi，出厂 320 dpi
        val d = DisplayDensity.decide(224.117f, 224.778f, 320)

        assertEquals(Reason.Applied, d.reason)
        assertTrue(d.applied)
        assertEquals(272, d.densityDpi)
        assertEquals(0.85f, d.ratio, 0.005f)
        // 横屏 2000 × 1200 px：逻辑尺寸约 1176 × 706，1 dp 和 iPad 一样大
        assertEquals(1176f, 2000f / (d.densityDpi / 160f), 1f)
        assertEquals(ipadMmPerDp, mmPerDp(224.45f, d.densityDpi), 0.002f)
    }

    @Test
    fun smallTablet_largerThanIpad_isShrunk() {
        // 8.7 寸 1340 × 800，厂商按 240 dpi 上报
        val ppi = diagonalPpi(1340, 800, 8.7f)
        val d = DisplayDensity.decide(ppi, ppi, 240)

        assertEquals(Reason.Applied, d.reason)
        assertEquals(217, d.densityDpi)
        assertEquals(ipadMmPerDp, mmPerDp(ppi, d.densityDpi), 0.002f)
    }

    @Test
    fun tabletsNotLargerThanIpad_areLeftAlone() {
        // 11 寸 2560 × 1600 按 320 dpi：1 dp = 0.185 mm，已经比 iPad 小
        val ppi11 = diagonalPpi(2560, 1600, 11f)
        val d11 = DisplayDensity.decide(ppi11, ppi11, 320)
        assertEquals(Reason.NotNeeded, d11.reason)
        assertEquals(320, d11.densityDpi)
        assertEquals(1f, d11.ratio, 0f)
        assertTrue(!d11.applied)

        // 12.6 寸 2560 × 1600 按 280 dpi
        val ppi126 = diagonalPpi(2560, 1600, 12.6f)
        val d126 = DisplayDensity.decide(ppi126, ppi126, 280)
        assertEquals(Reason.NotNeeded, d126.reason)
        assertEquals(280, d126.densityDpi)
    }

    @Test
    fun ratioHasAFloor() {
        // 面板只有 120 ppi 却按 320 dpi 上报：按公式要缩到 0.45，但最多缩到 0.8
        val d = DisplayDensity.decide(120f, 120f, 320)

        assertEquals(Reason.Applied, d.reason)
        assertEquals(256, d.densityDpi)
        assertEquals(0.8f, d.ratio, 0.001f)
    }

    @Test
    fun neverEnlarges_andRatioStaysInRange() {
        val stableValues = listOf(120, 160, 213, 240, 280, 320, 360, 420, 480, 560)
        var ppi = 100f
        while (ppi <= 600f) {
            for (stable in stableValues) {
                val d = DisplayDensity.decide(ppi, ppi, stable)
                assertTrue("ppi=$ppi stable=$stable -> ${d.densityDpi}", d.densityDpi <= stable)
                assertTrue("ppi=$ppi stable=$stable ratio=${d.ratio}", d.ratio in 0.79f..1f)
                if (d.applied) assertTrue(d.densityDpi < stable)
            }
            ppi += 7f
        }
    }

    @Test
    fun untrustedPpi_isIgnored() {
        val cases = listOf(
            Triple(0f, 0f, "没有数据"),
            Triple(-224f, -224f, "负数"),
            Triple(Float.NaN, 224f, "NaN"),
            Triple(224f, Float.POSITIVE_INFINITY, "无穷大"),
            Triple(99f, 99f, "低于下限"),
            Triple(601f, 601f, "高于上限"),
            Triple(160f, 320f, "横竖方向相差太大"),
        )
        for ((x, y, why) in cases) {
            val d = DisplayDensity.decide(x, y, 320)
            assertEquals(why, Reason.Untrusted, d.reason)
            assertEquals(why, 320, d.densityDpi)
            assertEquals(why, 1f, d.ratio, 0f)
            assertTrue(why, !d.applied)
        }
    }

    @Test
    fun invalidStableDensity_isIgnored() {
        assertEquals(Reason.Untrusted, DisplayDensity.decide(224f, 224f, 0).reason)
        assertEquals(Reason.Untrusted, DisplayDensity.decide(224f, 224f, -1).reason)
    }

    @Test
    fun axisDifference_boundary() {
        // 相差 8.7%：可信；相差 11.1%：不可信
        assertEquals(Reason.Applied, DisplayDensity.decide(200f, 219f, 320).reason)
        assertEquals(Reason.Untrusted, DisplayDensity.decide(200f, 225f, 320).reason)
    }

    @Test
    fun reasonCodes_areStableBecauseTheyAreReported() {
        assertEquals("applied", Reason.Applied.code)
        assertEquals("not_needed", Reason.NotNeeded.code)
        assertEquals("untrusted", Reason.Untrusted.code)
    }
}
