package com.harrsh.nudge

import android.app.Activity
import android.os.Build
import androidx.credentials.CreateCredentialResponse
import androidx.credentials.CreatePublicKeyCredentialRequest
import androidx.credentials.CreatePublicKeyCredentialResponse
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.GetPublicKeyCredentialOption
import androidx.credentials.PublicKeyCredential
import androidx.credentials.SignalCredentialStateResponse
import androidx.credentials.SignalUnknownCredentialRequest
import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.exceptions.domerrors.InvalidStateError
import androidx.credentials.exceptions.publickeycredential.CreatePublicKeyCredentialDomException
import androidx.credentials.exceptions.publickeycredential.SignalCredentialStateException
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executor

// Makes and uses passkeys with the password manager of the phone. It takes the request of the server as it is, and gives the answer the server reads. The other side is lib/core/account/passkeys.dart, where an error code is the name of an `AuthFailure`.
class Passkeys(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler {
    private val manager by lazy { CredentialManager.create(activity) }
    private val mainThread = Executor { activity.runOnUiThread(it) }

    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            // Android has passkeys since version 9.
            "isSupported" -> result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.P)

            "create" -> create(requireNotNull(call.arguments as? String), result)

            "get" -> get(requireNotNull(call.arguments as? String), result)

            "forget" -> forget(requireNotNull(call.arguments as? String), result)

            else -> result.notImplemented()
        }
    }

    private fun create(
        request: String,
        result: MethodChannel.Result,
    ) {
        manager.createCredentialAsync(
            activity,
            CreatePublicKeyCredentialRequest(request),
            null,
            mainThread,
            object : CredentialManagerCallback<CreateCredentialResponse, CreateCredentialException> {
                override fun onResult(result_: CreateCredentialResponse) {
                    result.success((result_ as CreatePublicKeyCredentialResponse).registrationResponseJson)
                }

                override fun onError(e: CreateCredentialException) {
                    val isKnown = (e as? CreatePublicKeyCredentialDomException)?.domError is InvalidStateError
                    result.error(
                        when {
                            e is CreateCredentialCancellationException -> CANCELLED
                            isKnown -> "passkeyExists"
                            else -> "passkeyNotAdded"
                        },
                        e.type,
                        null,
                    )
                }
            },
        )
    }

    private fun get(
        request: String,
        result: MethodChannel.Result,
    ) {
        manager.getCredentialAsync(
            activity,
            GetCredentialRequest(listOf(GetPublicKeyCredentialOption(request))),
            null,
            mainThread,
            object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                override fun onResult(result_: GetCredentialResponse) {
                    result.success((result_.credential as PublicKeyCredential).authenticationResponseJson)
                }

                override fun onError(e: GetCredentialException) {
                    result.error(
                        when (e) {
                            is GetCredentialCancellationException -> CANCELLED
                            is NoCredentialException -> "noPasskey"
                            else -> "passkeyFailed"
                        },
                        e.type,
                        null,
                    )
                }
            },
        )
    }

    // Tells the password manager that the server no longer knows a passkey, so it can remove it. Only Android 15 and newer can.
    private fun forget(
        request: String,
        result: MethodChannel.Result,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.VANILLA_ICE_CREAM) return result.success(null)
        manager.signalCredentialStateAsync(
            SignalUnknownCredentialRequest(request),
            mainThread,
            object : CredentialManagerCallback<SignalCredentialStateResponse, SignalCredentialStateException> {
                override fun onResult(result_: SignalCredentialStateResponse) {
                    result.success(null)
                }

                override fun onError(e: SignalCredentialStateException) {
                    result.error("passkeyNotRemoved", e.type, null)
                }
            },
        )
    }

    private companion object {
        // The user closed the dialog, which needs no message.
        const val CANCELLED = "cancelled"
    }
}
