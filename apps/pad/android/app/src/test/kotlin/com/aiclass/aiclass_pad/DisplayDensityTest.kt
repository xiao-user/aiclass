package com.aiclass.aiclass_pad

import com.aiclass.aiclass_pad.DisplayDensity.Reason
import kotlin.math.hypot
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DisplayDensityTest {
    private fun mmPerDp(ppi: Float, densityDpi: Int) = densityDpi / 160f * 25.4f / ppi

    private fun diagonalPpi(longPx: Int, shortPx: Int, inches: Float) = hypot(longPx.toFloat(), shortPx.toFloat()) / inches

    private val ipadMmPerDp = 25.4f / 132f

    @Test
    fun huaweiMediaPadC5_isShrunkToMatchIpad() {
        val d = DisplayDensity.decide(224.117f, 224.778f, 320)

        assertEquals(Reason.Applied, d.reason)
        assertTrue(d.applied)
        assertEquals(272, d.densityDpi)
        assertEquals(0.85f, d.ratio, 0.005f)
        assertEquals(1176f, 2000f / (d.densityDpi / 160f), 1f)
        assertEquals(ipadMmPerDp, mmPerDp(224.45f, d.densityDpi), 0.002f)
    }

    @Test
    fun smallTablet_largerThanIpad_isShrunk() {
        val ppi = diagonalPpi(1340, 800, 8.7f)
        val d = DisplayDensity.decide(ppi, ppi, 240)

        assertEquals(Reason.Applied, d.reason)
        assertEquals(217, d.densityDpi)
        assertEquals(ipadMmPerDp, mmPerDp(ppi, d.densityDpi), 0.002f)
    }

    @Test
    fun tabletsNotLargerThanIpad_areLeftAlone() {
        val ppi11 = diagonalPpi(2560, 1600, 11f)
        val d11 = DisplayDensity.decide(ppi11, ppi11, 320)
        assertEquals(Reason.NotNeeded, d11.reason)
        assertEquals(320, d11.densityDpi)
        assertEquals(1f, d11.ratio, 0f)
        assertTrue(!d11.applied)

        val ppi126 = diagonalPpi(2560, 1600, 12.6f)
        val d126 = DisplayDensity.decide(ppi126, ppi126, 280)
        assertEquals(Reason.NotNeeded, d126.reason)
        assertEquals(280, d126.densityDpi)
    }

    @Test
    fun ratioHasAFloor() {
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
