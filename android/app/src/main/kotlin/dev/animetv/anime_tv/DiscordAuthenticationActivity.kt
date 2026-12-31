package dev.animetv.anime_tv

import android.content.Intent
import android.os.Bundle
import com.discord.socialsdk.AuthenticationActivity

/**
 * The SDK explicitly launches its own component name. The manifest alias keeps
 * that contract while routing both SDK launches and external callbacks here.
 * Never replace or reconstruct the SDK's PKCE/state-bearing intent data.
 */
class DiscordAuthenticationActivity : AuthenticationActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        if (intent == null) intent = Intent()
        val kind = DiscordAuthenticationIntentPolicy.classify(intent?.dataString)
        // The bundled SDK dereferences intent.data on a fresh launch. Its
        // restoration path skips opening a browser and processes callbacks in
        // onResume instead. Use that path for a cold callback or invalid launch;
        // do not feed it a fabricated URL or depend on private SDK bundle keys.
        val sdkState = if (kind == DiscordAuthenticationIntentPolicy.Kind.AUTHORIZATION) {
            savedInstanceState
        } else {
            savedInstanceState ?: Bundle()
        }
        super.onCreate(sdkState)
        if (kind == DiscordAuthenticationIntentPolicy.Kind.INVALID) {
            finish()
            DiscordRichPresenceBridge.rejectInvalidAuthenticationLaunch()
        }
    }

    override fun onNewIntent(intent: Intent?) {
        if (DiscordAuthenticationIntentPolicy.classify(intent?.dataString) ==
            DiscordAuthenticationIntentPolicy.Kind.INVALID
        ) return // An empty/malformed intent must not replace a valid in-flight callback.
        super.onNewIntent(intent)
    }
}
