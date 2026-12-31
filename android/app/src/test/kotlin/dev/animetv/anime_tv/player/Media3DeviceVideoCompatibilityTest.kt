package dev.animetv.anime_tv.player

import org.junit.Assert.*
import org.junit.Test

class Media3DeviceVideoCompatibilityTest {
    private fun avoid(
        manufacturer: String = "Amazon", model: String = "AFTKRT", sdk: Int = 30,
        mime: String? = "video/hevc", width: Int = 3840, height: Int = 2160,
    ) = Media3BridgePolicy.avoidKnownCorruptVideoFormat(
        manufacturer, model, sdk, mime, width, height,
    )

    @Test fun onlyTheConfirmedNativeDeviceFormatIsAvoided() {
        assertTrue(avoid())
        assertTrue(avoid(manufacturer = "amazon", model = "aftkrt"))
        for (model in listOf("AFTKM", "AFTMM", "AFTKRT2", "", "AFTKRT ")) {
            assertFalse(avoid(model = model))
        }
        for (sdk in listOf(24, 29, 31, 36)) assertFalse(avoid(sdk = sdk))
        assertFalse(avoid(manufacturer = "NVIDIA"))
        for (mime in listOf(null, "video/avc", "video/av01", "video/dolby-vision", "audio/aac")) {
            assertFalse(avoid(mime = mime))
        }
    }

    @Test fun playable1080pAndUnknownDimensionsRemainAvailable() {
        for ((width, height) in listOf(
            1920 to 1080, 1280 to 720, -1 to -1, 0 to 0,
            4096 to 2160, 3840 to 2176, 2160 to 3840,
        )) assertFalse(avoid(width = width, height = height))
    }

    @Test fun recoveryRecognizesOnlyTheClosedTypedCause() {
        val failure = Media3DeviceVideoCompatibilityException()
        assertTrue(Media3BridgePolicy.isDeviceVideoCompatibilityFailure(failure))
        assertTrue(Media3BridgePolicy.isDeviceVideoCompatibilityFailure(
            IllegalStateException("wrapper", IllegalArgumentException("codec", failure)),
        ))
        assertFalse(Media3BridgePolicy.isDeviceVideoCompatibilityFailure(
            IllegalArgumentException("ERROR_CODE_FIRE_TV_HEVC_2160_UNSUPPORTED"),
        ))
        assertFalse(Media3BridgePolicy.isDeviceVideoCompatibilityFailure(
            IllegalStateException("network failure"),
        ))
    }
}
