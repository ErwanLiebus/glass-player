package com.glassplayer.app;

import android.Manifest;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.webkit.WebView;

import androidx.activity.result.ActivityResultLauncher;
import androidx.activity.result.contract.ActivityResultContracts;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    private NativeBridge nativeBridge;

    // Retour de l'écran « Accès à tous les fichiers »
    private final ActivityResultLauncher<Intent> storageLauncher =
            registerForActivityResult(new ActivityResultContracts.StartActivityForResult(), r -> {
                if (nativeBridge != null) nativeBridge.onStorageResult();
            });

    @Override
    public void onCreate(Bundle savedInstanceState) {
        // Plugins Capacitor conservés en secours (la page utilise d'abord le pont direct GlassNative)
        registerPlugin(MediaControlPlugin.class);
        registerPlugin(FolderAccessPlugin.class);
        registerPlugin(StoragePlugin.class);
        registerPlugin(BrightnessPlugin.class);
        super.onCreate(savedInstanceState);

        // Sert les fichiers du stockage à la WebView, en flux, sans copie
        getBridge().setWebViewClient(new SafWebViewClient(getBridge()));

        // Pont natif direct : window.GlassNative
        WebView web = getBridge().getWebView();
        nativeBridge = new NativeBridge(this, web, storageLauncher);
        web.addJavascriptInterface(nativeBridge, "GlassNative");
        web.getSettings().setMediaPlaybackRequiresUserGesture(false);
        if (Build.VERSION.SDK_INT >= 26) {
            // Le moteur de rendu garde une priorité « importante » même quand l'application n'est plus visible :
            // le son (Web Audio) n'est plus privé de CPU en arrière-plan ou écran éteint
            web.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, false);
        }

        // Dès le lancement : canal de notification prêt + autorisation des notifications (Android 13+)
        MediaPlaybackService.ensureChannel(this);
        if (Build.VERSION.SDK_INT >= 33
                && ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED) {
            ActivityCompat.requestPermissions(this, new String[]{Manifest.permission.POST_NOTIFICATIONS}, 4711);
        }
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == NativeBridge.REQ_STORAGE && nativeBridge != null) nativeBridge.onStorageResult();
    }

    @Override
    public void onStop() {
        super.onStop();
        keepWebViewAlive();
    }

    private void keepWebViewAlive() {
        if (getBridge() != null && getBridge().getWebView() != null) {
            getBridge().getWebView().onResume();
            getBridge().getWebView().resumeTimers();
        }
    }

    @Override
    public void onPause() {
        // L'écran de veille ne doit jamais retenir l'écran hors premier plan.
        ScreenControl.setKeepScreenOn(this, false);
        super.onPause();
        // Garde la WebView active : la lecture continue écran éteint / application en arrière-plan
        if (getBridge() != null && getBridge().getWebView() != null) {
            getBridge().getWebView().onResume();
            getBridge().getWebView().resumeTimers();
        }
    }
}
