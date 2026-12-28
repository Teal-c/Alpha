package local.alpha.tv

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.system.exitProcess

/** What the application asks of Android: see core/device/android_device.dart. */
class MainActivity : FlutterActivity() {
    private lateinit var turning: Turning

    override fun onCreate(savedInstanceState: Bundle?) {
        turning = Turning(this)
        turning.start()
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val updates = Updates(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "alpha/android").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "device" -> result.success(describe())
                    "install" -> updates.install(call.arguments as String, result)
                    "turn" -> {
                        when (val lying = call.arguments as Boolean?) {
                            null -> turning.release()
                            else -> turning.ask(lying)
                        }
                        result.success(null)
                    }
                    "background" -> result.success(moveTaskToBack(true))
                    "quit" -> {
                        result.success(null)
                        finishAndRemoveTask()
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun describe() = mapOf(
        "data" to filesDir.path,
        "cache" to cacheDir.path,
        "name" to "${Build.MANUFACTURER.replaceFirstChar(Char::uppercase)} ${Build.MODEL}",
        "key" to DataKey(filesDir).read(),
        "touch" to turning.touch,
    )

    override fun onDestroy() {
        UpdateReceiver.onEnd = null
        turning.disable()
        super.onDestroy()
        // The player lives in native threads: they would outlast the screen.
        if (isFinishing) exitProcess(0)
    }
}
