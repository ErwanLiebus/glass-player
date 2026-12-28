package com.glassplayer.app;

import android.app.Activity;

import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

/**
 * Luminosité native de la fenêtre et écran de veille.
 * Secours Capacitor : la page utilise d'abord le pont direct GlassNative,
 * qui appelle exactement le même code ScreenControl.
 */
@CapacitorPlugin(name = "Brightness")
public class BrightnessPlugin extends Plugin {

    /** value : 0.01 à 1.0, ou -1 pour revenir à la luminosité du système. */
    @PluginMethod
    public void setBrightness(final PluginCall call) {
        final Activity activity = getActivity();
        if (activity == null) {
            call.reject("activity");
            return;
        }
        Float value = call.getFloat("value", -1f);
        Integer duration = call.getInt("durationMs", 0);
        ScreenControl.setBrightness(
                activity,
                value == null ? -1f : value,
                duration == null ? 0 : duration);
        call.resolve();
    }

    /** Maintient l'écran allumé et masque les barres système pendant le diaporama. */
    @PluginMethod
    public void setKeepScreenOnNative(final PluginCall call) {
        final Activity activity = getActivity();
        if (activity == null) {
            call.reject("activity");
            return;
        }
        Boolean enabled = call.getBoolean("value", false);
        ScreenControl.setKeepScreenOn(activity, enabled != null && enabled);
        call.resolve();
    }
}
