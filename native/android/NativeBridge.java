package com.glassplayer.app;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.provider.Settings;
import android.util.Log;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;

import androidx.activity.result.ActivityResultLauncher;
import androidx.core.app.ActivityCompat;
import androidx.core.app.NotificationManagerCompat;
import androidx.core.content.ContextCompat;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Pont natif direct : exposé à la page sous le nom « GlassNative » (addJavascriptInterface).
 * Il ne dépend PAS du mécanisme de plugins Capacitor : la page appelle invoke(id, méthode, json)
 * et reçoit le résultat par window.__gnDone(id, ok, valeur). Les évènements (boutons de la
 * notification, écran de verrouillage…) arrivent par window.__gnEvent(type, données).
 */
public class NativeBridge {
    private static final String TAG = "GlassNative";
    public static final int REQ_STORAGE = 9002;
    private static final Object PENDING = new Object();

    static final Set<String> EXT = new HashSet<>(Arrays.asList(
            "mp3", "flac", "wav", "ogg", "oga", "m4a", "aac", "opus", "wma", "mka", "aif", "aiff",
            "mp4", "m4v", "mkv", "webm", "mov", "avi",
            "jpg", "jpeg", "png", "webp", "gif", "avif", "bmp"));

    static boolean media(String name) {
        int i = name.lastIndexOf('.');
        return i > 0 && EXT.contains(name.substring(i + 1).toLowerCase(Locale.ROOT));
    }

    private final Activity act;
    private final WebView web;
    private final ActivityResultLauncher<Intent> launcher;
    private final ExecutorService pool = Executors.newFixedThreadPool(3);
    // Les appels media.* passent par UN SEUL thread : une mise à jour ancienne ne peut plus écraser une récente
    private final ExecutorService mediaPool = Executors.newSingleThreadExecutor();
    private volatile String pendingStorageId;

    public NativeBridge(Activity act, WebView web, ActivityResultLauncher<Intent> launcher) {
        this.act = act;
        this.web = web;
        this.launcher = launcher;
        MediaPlaybackService.addListener((type, pos) -> {
            try {
                JSONObject o = new JSONObject();
                o.put("type", type);
                o.put("position", pos);
                event("action", o);
            } catch (Exception ignored) { }
        });
    }

    @JavascriptInterface
    public String ping() {
        return "ok sdk" + Build.VERSION.SDK_INT;
    }

    /** Appel asynchrone depuis la page. */
    @JavascriptInterface
    public void invoke(final String id, final String method, final String argsJson) {
        if (id == null || id.isEmpty() || id.length() > 64 || method == null || method.length() > 64
                || (argsJson != null && argsJson.length() > 4_000_000)) {
            if (id != null && !id.isEmpty() && id.length() <= 64) done(id, false, "appel natif invalide");
            return;
        }
        (method.startsWith("media.") ? mediaPool : pool).execute(() -> {
            try {
                JSONObject a = (argsJson == null || argsJson.isEmpty()) ? new JSONObject() : new JSONObject(argsJson);
                Object r = dispatch(id, method, a);
                if (r != PENDING) done(id, true, r);
            } catch (Throwable t) {
                Log.e(TAG, method, t);
                done(id, false, t.getMessage() != null ? t.getMessage() : t.toString());
            }
        });
    }

    private Object dispatch(String id, String m, JSONObject a) throws Exception {
        switch (m) {
            case "storage.status": return status();
            case "storage.requestAllFiles": return requestStorage(id);
            case "storage.list": return list(a.getString("path"));
            case "storage.scan": return scan(a.getString("path"));
            case "pref.get": {
                String k = checkedPrefKey(a.optString("key", ""));
                JSONObject r = new JSONObject();
                r.put("value", prefs().getString(k, ""));
                return r;
            }
            case "pref.set": {
                String k = checkedPrefKey(a.optString("key", "")), v = a.optString("value", "");
                if (v.length() > 2_000_000) throw new IllegalArgumentException("préférence trop volumineuse");
                SharedPreferences.Editor e = prefs().edit();
                if (v.isEmpty()) e.remove(k); else e.putString(k, v);
                e.apply();
                return new JSONObject();
            }
            case "brightness.set":
                ScreenControl.setBrightness(act, (float) a.optDouble("value", -1), a.optInt("durationMs", 0));
                return new JSONObject();
            case "screen.keepOn":
                ScreenControl.setKeepScreenOn(act, a.optBoolean("value", false));
                return new JSONObject();
            case "media.init": {
                MediaPlaybackService.ensureChannel(act);
                JSONObject r = new JSONObject();
                r.put("notifications", NotificationManagerCompat.from(act).areNotificationsEnabled());
                r.put("sdk", Build.VERSION.SDK_INT);
                return r;
            }
            case "media.update":
                MediaPlaybackService.push(act, a.optString("title", ""), a.optString("artist", ""), a.optString("album", ""),
                        (long) a.optDouble("durationMs", 0), (long) a.optDouble("positionMs", 0),
                        a.optBoolean("playing", false), a.optString("artwork", ""));
                return new JSONObject();
            case "media.stop":
                act.stopService(new Intent(act, MediaPlaybackService.class));
                return new JSONObject();
            case "media.openSettings": openNotificationSettings(); return new JSONObject();
            default: throw new IllegalArgumentException("méthode inconnue : " + m);
        }
    }

    private static String checkedPrefKey(String key) {
        if (key == null || !key.matches("[A-Za-z0-9._-]{1,80}")) {
            throw new IllegalArgumentException("clé de préférence invalide");
        }
        return key;
    }

    private File checkedStorageDir(String path) throws Exception {
        if (path == null || path.length() > 4096) throw new Exception("introuvable");
        File dir = new File(path).getCanonicalFile();
        String p = dir.getPath();
        if (!p.equals("/storage") && !p.startsWith("/storage/")) throw new Exception("permission");
        if (!dir.isDirectory()) throw new Exception("introuvable");
        return dir;
    }

    // ---------- stockage ----------
    private boolean granted() {
        if (Build.VERSION.SDK_INT >= 30) return Environment.isExternalStorageManager();
        return ContextCompat.checkSelfPermission(act, Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED;
    }

    private JSONObject entry(String name, String path) throws Exception {
        JSONObject o = new JSONObject();
        o.put("name", name);
        o.put("path", path);
        return o;
    }

    private JSONObject status() throws Exception {
        JSONObject o = new JSONObject();
        o.put("sdk", Build.VERSION.SDK_INT);
        o.put("granted", granted());
        File primary = Environment.getExternalStorageDirectory();
        String pp = primary.getAbsolutePath();
        JSONArray roots = new JSONArray();
        roots.put(entry("Stockage interne", pp));
        File[] ext = act.getExternalFilesDirs(null);
        if (ext != null) {
            for (File d : ext) {
                if (d == null) continue;
                String p = d.getAbsolutePath();
                int k = p.indexOf("/Android/data");
                if (k > 0) {
                    String r = p.substring(0, k);
                    if (!r.equals(pp)) roots.put(entry("Carte SD / USB (" + new File(r).getName() + ")", r));
                }
            }
        }
        JSONArray shortcuts = new JSONArray();
        for (String n : new String[]{"Music", "Download", "Movies", "DCIM", "Pictures", "Documents", "Podcasts"}) {
            File f = new File(primary, n);
            if (f.isDirectory()) shortcuts.put(entry(n, f.getAbsolutePath()));
        }
        o.put("roots", roots);
        o.put("shortcuts", shortcuts);
        return o;
    }

    private Object requestStorage(final String id) throws Exception {
        if (granted()) return status();
        if (pendingStorageId != null) throw new Exception("demande de permission déjà en cours");
        pendingStorageId = id;
        if (Build.VERSION.SDK_INT >= 30) {
            act.runOnUiThread(() -> {
                try {
                    launcher.launch(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                            Uri.parse("package:" + act.getPackageName())));
                } catch (Exception e) {
                    try {
                        launcher.launch(new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION));
                    } catch (Exception e2) {
                        pendingStorageId = null;
                        done(id, false, "réglages indisponibles");
                    }
                }
            });
        } else {
            act.runOnUiThread(() -> ActivityCompat.requestPermissions(act,
                    new String[]{Manifest.permission.READ_EXTERNAL_STORAGE}, REQ_STORAGE));
        }
        return PENDING;
    }

    /** Appelé par MainActivity au retour de l'écran des réglages / de la demande de permission. */
    public void onStorageResult() {
        String id = pendingStorageId;
        pendingStorageId = null;
        if (id == null) return;
        pool.execute(() -> {
            try { done(id, true, status()); } catch (Exception e) { done(id, false, String.valueOf(e.getMessage())); }
        });
    }

    private JSONObject list(String path) throws Exception {
        if (!granted()) throw new Exception("permission");
        File dir = checkedStorageDir(path);
        File[] kids = dir.listFiles();
        if (kids == null) throw new Exception(dir.isDirectory() ? "permission" : "introuvable");
        JSONArray dirs = new JSONArray(), files = new JSONArray();
        for (File f : kids) {
            String n = f.getName();
            if (n.startsWith(".")) continue;
            if (f.isDirectory()) {
                dirs.put(entry(n, f.getAbsolutePath()));
            } else if (media(n)) {
                JSONObject o = entry(n, f.getAbsolutePath());
                o.put("size", f.length());
                o.put("mod", f.lastModified());
                o.put("ct", creationMs(f));
                files.put(o);
            }
        }
        JSONObject r = new JSONObject();
        r.put("path", dir.getAbsolutePath());
        File par = dir.getParentFile();
        if (par != null) r.put("parent", par.getAbsolutePath());
        r.put("dirs", dirs);
        r.put("files", files);
        return r;
    }

    private JSONObject scan(String path) throws Exception {
        if (!granted()) throw new Exception("permission");
        File root = checkedStorageDir(path);
        JSONArray out = new JSONArray();
        walk(root, root.getAbsolutePath().length(), out, 0, new HashSet<>());
        JSONObject r = new JSONObject();
        r.put("files", out);
        return r;
    }

    private void walk(File dir, int rootLen, JSONArray out, int depth, Set<String> visited) throws Exception {
        if (depth > 16 || out.length() >= 200_000) return;
        File canonicalDir = dir.getCanonicalFile();
        if (!visited.add(canonicalDir.getPath())) return;
        File[] kids = canonicalDir.listFiles();
        if (kids == null) return;
        for (File f : kids) {
            if (out.length() >= 200_000) break;
            String n = f.getName();
            if (n.startsWith(".")) continue;
            try {
                if (java.nio.file.Files.isSymbolicLink(f.toPath())) continue;
            } catch (Throwable ignored) { }
            if (f.isDirectory()) {
                walk(f, rootLen, out, depth + 1, visited);
            } else if (media(n)) {
                String abs = f.getAbsolutePath();
                JSONObject o = entry(n, abs);
                o.put("rel", abs.substring(Math.min(rootLen + 1, abs.length())));
                o.put("size", f.length());
                o.put("mod", f.lastModified());
                o.put("ct", creationMs(f));
                out.put(o);
            }
        }
    }

    /** Date de création du fichier si le système l'expose (Android 8+), sinon 0 : la page utilise alors la date de modification. */
    private static long creationMs(File f) {
        if (Build.VERSION.SDK_INT >= 26) {
            try {
                long t = java.nio.file.Files.readAttributes(f.toPath(), java.nio.file.attribute.BasicFileAttributes.class)
                        .creationTime().toMillis();
                if (t > 0 && t <= System.currentTimeMillis() + 86400000L) return t;
            } catch (Throwable ignored) { }
        }
        return 0;
    }

    private SharedPreferences prefs() {
        return act.getSharedPreferences("glass_prefs", Context.MODE_PRIVATE);
    }

    private void openNotificationSettings() {
        Intent i;
        if (Build.VERSION.SDK_INT >= 26) {
            i = new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, act.getPackageName());
        } else {
            i = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + act.getPackageName()));
        }
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        act.startActivity(i);
    }

    // ---------- retour vers la page ----------
    private static String json(Object v) {
        if (v == null) return "null";
        if (v instanceof JSONObject || v instanceof JSONArray || v instanceof Number || v instanceof Boolean) return v.toString();
        return JSONObject.quote(String.valueOf(v));
    }

    private void done(String id, boolean ok, Object val) {
        final String js = "window.__gnDone&&window.__gnDone(" + JSONObject.quote(id) + "," + ok + "," + json(val) + ")";
        web.post(() -> web.evaluateJavascript(js, null));
    }

    private void event(String type, Object data) {
        final String js = "window.__gnEvent&&window.__gnEvent(" + JSONObject.quote(type) + "," + json(data) + ")";
        web.post(() -> web.evaluateJavascript(js, null));
    }
}
