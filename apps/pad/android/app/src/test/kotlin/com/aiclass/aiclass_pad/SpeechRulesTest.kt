package com.aiclass.aiclass_pad

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SpeechRulesTest {
    @Test
    fun utteranceIdsRoundTrip() {
        assertEquals("explain-12", SpeechRules.utteranceId(12))
        assertEquals(12, SpeechRules.idOf("explain-12"))
    }

    @Test
    fun foreignOrBrokenUtteranceIdsAreIgnored() {
        assertNull(SpeechRules.idOf(null))
        assertNull(SpeechRules.idOf("other-3"))
        assertNull(SpeechRules.idOf("explain-"))
        assertNull(SpeechRules.idOf("explain-x"))
    }

    @Test
    fun speechRateFollowsTheSpeedWithinLimits() {
        assertEquals(1f, SpeechRules.rate(1.0), 0f)
        assertEquals(0.75f, SpeechRules.rate(0.75), 0f)
        assertEquals(1.5f, SpeechRules.rate(1.5), 0f)
        assertEquals(0.5f, SpeechRules.rate(0.1), 0f)
        assertEquals(2f, SpeechRules.rate(9.0), 0f)
    }

    @Test
    fun onlyAnAvailableLanguageOnAReadyEngineIsUsable() {
        // TextToSpeech：LANG_COUNTRY_VAR_AVAILABLE 2、LANG_COUNTRY_AVAILABLE 1、LANG_AVAILABLE 0、
        // LANG_MISSING_DATA -1、LANG_NOT_SUPPORTED -2；初始化 SUCCESS 0、ERROR -1
        assertTrue(SpeechRules.usable(0, 1))
        assertTrue(SpeechRules.usable(0, 0))
        assertFalse(SpeechRules.usable(0, -1))
        assertFalse(SpeechRules.usable(0, -2))
        assertFalse(SpeechRules.usable(-1, 1))
        assertFalse(SpeechRules.usable(null, 1))
    }
}
