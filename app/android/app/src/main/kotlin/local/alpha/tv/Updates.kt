package local.alpha.tv

import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

/** Hands a new version, already checked, to the installer of Android. */
class Updates(private val activity: FlutterActivity) {
    private var waiting: MethodChannel.Result? = null

    /**
     * Answers "permission" once the setting to change is shown, "cancelled" or
     * "failed". A success needs no answer: Android closes this version.
     */
    fun install(path: String, result: MethodChannel.Result) {
        answer("cancelled")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !activity.packageManager.canRequestPackageInstalls()
        ) {
            showPermission()
            return result.success("permission")
        }
        waiting = result
        UpdateReceiver.onEnd = ::answer
        thread {
            try {
                send(File(path))
            } catch (_: IOException) {
                activity.runOnUiThread { answer("failed") }
            }
        }
    }

    private fun answer(word: String) {
        waiting?.success(word)
        waiting = null
    }

    private fun showPermission() {
        val ours = Uri.parse("package:${activity.packageName}")
        try {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, ours))
        } catch (_: ActivityNotFoundException) {
            // Some televisions only have the general page.
            activity.startActivity(Intent(Settings.ACTION_SETTINGS))
        }
    }

    private fun send(apk: File) {
        val installer = activity.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(activity.packageName)
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            session.openWrite("alpha", 0, apk.length()).use { target ->
                apk.inputStream().use { it.copyTo(target) }
                session.fsync(target)
            }
            val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val answer = PendingIntent.getBroadcast(
                activity,
                id,
                Intent(activity, UpdateReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or mutable,
            )
            session.commit(answer.intentSender)
        }
    }
}

/** What Android says of the installation. Closed to the other applications. */
class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val question = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
                context.startActivity(question.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            PackageInstaller.STATUS_SUCCESS -> Unit
            PackageInstaller.STATUS_FAILURE_ABORTED -> onEnd?.invoke("cancelled")
            else -> onEnd?.invoke("failed")
        }
    }

    companion object {
        var onEnd: ((String) -> Unit)? = null
    }
}
