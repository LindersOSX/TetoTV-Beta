package dev.animetv.anime_tv

internal object TestApkInstallCallbackPolicy {
    fun accepts(
        packageName: String,
        expectedSessionId: Int,
        expectedToken: String?,
        action: String?,
        data: String?,
        sessionId: Int,
    ): Boolean = expectedSessionId >= 0 && !expectedToken.isNullOrBlank() &&
        action == "$packageName.TEST_APK_RESULT" &&
        data == "tetotv-install://result/$expectedToken" &&
        sessionId == expectedSessionId
}
