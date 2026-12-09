package ca.bunker41.magpie.haptics

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.HapticFeedbackConstants
import android.view.View

/**
 * Haptic feedback for the `haptics` bridge component and the scanner.
 * Prefers View.performHapticFeedback (respects the person's touch-feedback setting) and falls
 * back to the Vibrator's predefined effects when there is no attached view.
 */
object Haptics {
    enum class Style { SUCCESS, ERROR, LIGHT }

    fun styleOf(value: String?): Style = when (value) {
        "success" -> Style.SUCCESS
        "error" -> Style.ERROR
        else -> Style.LIGHT
    }

    fun perform(context: Context, view: View?, style: Style) {
        if (view != null && view.isAttachedToWindow && view.performHapticFeedback(constantFor(style))) return
        vibrate(context, style)
    }

    private fun constantFor(style: Style): Int = when (style) {
        Style.SUCCESS -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY
        Style.ERROR -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS
        Style.LIGHT -> HapticFeedbackConstants.CLOCK_TICK
    }

    private fun vibrate(context: Context, style: Style) {
        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Vibrator::class.java)
        } ?: return
        if (!vibrator.hasVibrator()) return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val effect = when (style) {
                    Style.SUCCESS -> VibrationEffect.EFFECT_CLICK
                    Style.ERROR -> VibrationEffect.EFFECT_DOUBLE_CLICK
                    Style.LIGHT -> VibrationEffect.EFFECT_TICK
                }
                vibrator.vibrate(VibrationEffect.createPredefined(effect))
            } else {
                // API 28: predefined effects don't exist yet; approximate with short pulses.
                val effect = when (style) {
                    Style.SUCCESS -> VibrationEffect.createOneShot(30, VibrationEffect.DEFAULT_AMPLITUDE)
                    Style.ERROR -> VibrationEffect.createWaveform(longArrayOf(0, 40, 60, 40), -1)
                    Style.LIGHT -> VibrationEffect.createOneShot(10, VibrationEffect.DEFAULT_AMPLITUDE)
                }
                vibrator.vibrate(effect)
            }
        } catch (_: SecurityException) {
            // VIBRATE is a normal permission declared in the manifest; ignore OEM oddities.
        }
    }
}
