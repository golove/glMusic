package com.golove.glmusic

import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

class SanityTest {
    @Test
    fun appVersionName_isConfigured() = runTest {
        assertEquals("0.4.7", BuildConfig.VERSION_NAME)
        assertEquals("com.golove.glmusic", BuildConfig.APPLICATION_ID)
    }
}
