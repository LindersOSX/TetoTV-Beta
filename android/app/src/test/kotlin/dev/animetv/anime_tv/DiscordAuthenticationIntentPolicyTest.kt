package dev.animetv.anime_tv

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DiscordAuthenticationIntentPolicyTest {
    private val policy = DiscordAuthenticationIntentPolicy
    private val authorize = "https://discord.com/oauth2/authorize?client_id=1536801401710055474&state=fixture&code_challenge=fixture"
    private val callback = "discord-1536801401710055474:/authorize/callback"

    @Test fun `missing or malformed launch is dismissed`() {
        for (value in listOf(null, "", " ", "https://", "discord-1536801401710055474:",
            "$callback?code=%GG", "$callback?code=x\n", "$callback?code=" + "x".repeat(16_384))) {
            assertEquals(DiscordAuthenticationIntentPolicy.Kind.INVALID, policy.classify(value))
        }
    }

    @Test fun `official outgoing authorization is allowed without rewriting state`() {
        for (value in listOf(authorize, authorize.replace("https://", "HTTPS://"),
            authorize.replace("discord.com/", "discord.com:443/"),
            "$authorize&redirect_uri=discord-1536801401710055474%3A%2Fauthorize%2Fcallback")) {
            assertEquals(DiscordAuthenticationIntentPolicy.Kind.AUTHORIZATION, policy.classify(value))
        }
    }

    @Test fun `only this application's callback path is delivered to SDK`() {
        for (value in listOf(callback, "$callback?code=fixture%2Bcode&state=fixture%2Fstate",
            "$callback?error=access_denied&state=fixture")) {
            assertEquals(DiscordAuthenticationIntentPolicy.Kind.CALLBACK, policy.classify(value))
        }
    }

    @Test fun `unexpected authorities schemes ports fragments and paths are rejected`() {
        for (value in listOf(
            authorize.replace("https:", "http:"),
            authorize.replace("discord.com", "discord.com.evil.invalid"),
            authorize.replace("discord.com", "evil.invalid@discord.com"),
            authorize.replace("discord.com", "discord.com@evil.invalid"),
            authorize.replace("discord.com", "discord.com:444"),
            authorize.replace("discord.com", "discord.com."),
            authorize.replace("/oauth2/authorize", "/oauth2/authorize/unexpected"),
            "$authorize#fragment", "$callback#fragment",
            callback.replace("1536801401710055474", "123"),
            callback.replace(":/", "://unexpected/"),
            callback.replace("/authorize/callback", "/different"),
            "javascript:alert(1)", "file:///authorize/callback",
        )) assertEquals(DiscordAuthenticationIntentPolicy.Kind.INVALID, policy.classify(value))
    }

    @Test fun `missing wrong or duplicate client id cannot start authorization`() {
        for (value in listOf(authorize.replace("client_id=1536801401710055474&", ""),
            authorize.replace("1536801401710055474", "123"),
            "$authorize&client_id=1536801401710055474",
            "$authorize&client%5Fid=123")) {
            assertEquals(DiscordAuthenticationIntentPolicy.Kind.INVALID, policy.classify(value))
        }
    }

    @Test fun `guard subclasses bundled SDK and keeps its incoming-intent ABI`() {
        val guard = Class.forName("dev.animetv.anime_tv.DiscordAuthenticationActivity", false, javaClass.classLoader)
        assertEquals("com.discord.socialsdk.AuthenticationActivity", guard.superclass?.name)
        assertEquals(Void.TYPE, guard.getDeclaredMethod("onCreate", android.os.Bundle::class.java).returnType)
        assertEquals(Void.TYPE, guard.getDeclaredMethod("onNewIntent", android.content.Intent::class.java).returnType)
    }

    @Test fun `invalid launch takes SDK restoration path before finishing and is not logged`() {
        val relative = "src/main/kotlin/dev/animetv/anime_tv/DiscordAuthenticationActivity.kt"
        val source = generateSequence(File(System.getProperty("user.dir") ?: ".")) { it.parentFile }
            .take(6).flatMap { dir -> sequenceOf(File(dir, relative), File(dir, "app/$relative"),
                File(dir, "android/app/$relative")) }.first(File::isFile).readText()
        assertTrue(source.contains("savedInstanceState ?: Bundle()"))
        assertTrue(source.indexOf("super.onCreate(sdkState)") < source.indexOf("finish()"))
        assertTrue(source.contains("rejectInvalidAuthenticationLaunch()"))
        assertTrue(source.contains("super.onNewIntent(intent)"))
        for (forbidden in listOf("Log.", "println(", "Uri.parse(", "getDeclaredField(", "putBoolean(")) {
            assertTrue("Guard must not log or forge SDK state: $forbidden", !source.contains(forbidden))
        }
    }
}
