package local.alpha.tv

import android.app.Activity
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.provider.Settings
import android.view.OrientationEventListener

/**
 * Which way the screen stands. A phone follows the hand; a button may turn it
 * first, until the phone itself is held that way. Anything larger lies.
 */
class Turning(private val activity: Activity) : OrientationEventListener(activity) {
    private var lying = false

    /** Some boxes claim to have a touch screen: a television has none. */
    val touch: Boolean
        get() = activity.packageManager.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN) &&
            (BuildConfig.AS_PHONE ||
                activity.resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK !=
                Configuration.UI_MODE_TYPE_TELEVISION)

    /** The same limit as in ui/phone/phone.dart. */
    fun start() {
        val limit = if (BuildConfig.AS_PHONE) 600 else 500
        val small = activity.resources.configuration.smallestScreenWidthDp < limit
        activity.requestedOrientation =
            if (small && touch) ActivityInfo.SCREEN_ORIENTATION_USER
            else ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
    }

    fun ask(lying: Boolean) {
        this.lying = lying
        activity.requestedOrientation =
            if (lying) ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
            else ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        if (canDetectOrientation()) enable()
    }

    fun release() {
        disable()
        activity.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_USER
    }

    override fun onOrientationChanged(degrees: Int) {
        if (degrees == ORIENTATION_UNKNOWN || !follows()) return
        val side = degrees % 180
        val held = if (lying) side in 60..120 else side <= 25 || side >= 155
        if (held) release()
    }

    /** Off, letting go would turn the picture back at once. */
    private fun follows() = Settings.System.getInt(
        activity.contentResolver, Settings.System.ACCELEROMETER_ROTATION, 0
    ) == 1
}
