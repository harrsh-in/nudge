package com.harrsh.nudge

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.view.autofill.AutofillManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

// Opens the key of two-step verification. Android has no setting for the app that keeps such codes, so the password manager that fills in passwords comes first. The other side is lib/features/account/open_authenticator.dart.
class AuthenticatorLink(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "open" -> result.success(open(Uri.parse(requireNotNull(call.arguments as? String))))
            else -> result.notImplemented()
        }
    }

    // False when no app takes the link.
    private fun open(link: Uri): Boolean {
        val view = Intent(Intent.ACTION_VIEW, link)
        val inManager = passwordManager()?.let { Intent(view).setPackage(it) }
        val target =
            when {
                inManager?.resolveActivity(activity.packageManager) != null -> inManager
                view.resolveActivity(activity.packageManager) != null -> Intent.createChooser(view, null)
                else -> return false
            }
        activity.startActivity(target)
        return true
    }

    private fun passwordManager(): String? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            activity.getSystemService(AutofillManager::class.java)?.autofillServiceComponentName?.packageName
        } else {
            null
        }
}
