package dev.animetv.anime_tv

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TestApkInstallCallbackPolicyTest {
    private fun accepts(
        expectedSessionId: Int = 42,
        expectedToken: String? = "random-session-capability",
        action: String? = "dev.animetv.anime_tv.TEST_APK_RESULT",
        data: String? = "tetotv-install://result/random-session-capability",
        sessionId: Int = 42,
    ) = TestApkInstallCallbackPolicy.accepts(
        "dev.animetv.anime_tv", expectedSessionId, expectedToken, action, data, sessionId,
    )

    @Test fun currentExplicitCallbackIsAccepted() = assertTrue(accepts())
    @Test fun missingSessionIsRejected() = assertFalse(accepts(expectedSessionId = -1))
    @Test fun missingCapabilityIsRejected() = assertFalse(accepts(expectedToken = null))
    @Test fun blankCapabilityIsRejected() = assertFalse(accepts(expectedToken = " "))
    @Test fun missingActionIsRejected() = assertFalse(accepts(action = null))
    @Test fun foreignPackageIsRejected() = assertFalse(accepts(action = "another.app.TEST_APK_RESULT"))
    @Test fun staleSessionIsRejected() = assertFalse(accepts(sessionId = 41))
    @Test fun missingCallbackSessionIsRejected() = assertFalse(accepts(sessionId = -1))
    @Test fun wrongCapabilityIsRejected() = assertFalse(accepts(data = "tetotv-install://result/stale-token"))
    @Test fun missingDataIsRejected() = assertFalse(accepts(data = null))
    @Test fun alternateSchemeIsRejected() = assertFalse(accepts(data = "https://result/random-session-capability"))
}
