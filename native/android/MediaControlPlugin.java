package com.glassplayer.app;

import android.Manifest;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;

import androidx.core.app.NotificationManagerCompat;

import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;

/** Pont JS ⇄ session média Android (notification, écran de verrouillage, Bluetooth, HyperOS). */
@CapacitorPlugin(
        name = "MediaControl",
        permissions = {@Permission(strings = {Manifest.permission.POST_NOTIFICATIONS}, alias = "notifications")}
)
public class MediaControlPlugin extends Plugin {

    @Override
    public void load() {
        MediaPlaybackService.addListener((type, pos) -> {
            JSObject o = new JSObject();
            o.put("type", type);
            o.put("position", pos);
            notifyListeners("action", o);
        });
    }

    private boolean enabled() {
        return NotificationManagerCompat.from(getContext()).areNotificationsEnabled();
    }

    /** Appelé par la page dès le lancement : prépare le canal et renvoie l'état des notifications. */
    @PluginMethod
    public void init(PluginCall call) {
        MediaPlaybackService.ensureChannel(getContext());
        JSObject r = new JSObject();
        r.put("notifications", enabled());
        r.put("sdk", Build.VERSION.SDK_INT);
        call.resolve(r);
    }

    @PluginMethod
    public void requestPermission(PluginCall call) {
        if (Build.VERSION.SDK_INT >= 33 && getPermissionState("notifications") != PermissionState.GRANTED) {
            requestPermissionForAlias("notifications", call, "permDone");
        } else {
            call.resolve();
        }
    }

    @PermissionCallback
    private void permDone(PluginCall call) {
        call.resolve();
    }

    /** Ouvre les réglages de notification de l'application (si l'utilisateur les a refusées). */
    @PluginMethod
    public void openNotificationSettings(PluginCall call) {
        Intent i;
        if (Build.VERSION.SDK_INT >= 26) {
            i = new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, getContext().getPackageName());
        } else {
            i = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:" + getContext().getPackageName()));
        }
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        getContext().startActivity(i);
        call.resolve();
    }

    @PluginMethod
    public void update(PluginCall call) {
        MediaPlaybackService.push(
                getContext(),
                call.getString("title", ""),
                call.getString("artist", ""),
                call.getString("album", ""),
                (long) (double) call.getDouble("durationMs", 0.0),
                (long) (double) call.getDouble("positionMs", 0.0),
                Boolean.TRUE.equals(call.getBoolean("playing", false)),
                call.getString("artwork", "")
        );
        call.resolve();
    }

    @PluginMethod
    public void stop(PluginCall call) {
        getContext().stopService(new Intent(getContext(), MediaPlaybackService.class));
        call.resolve();
    }
}
