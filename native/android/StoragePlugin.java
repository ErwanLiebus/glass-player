package com.glassplayer.app;

import android.Manifest;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.provider.Settings;

import androidx.activity.result.ActivityResult;
import androidx.core.content.ContextCompat;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.ActivityCallback;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;

import java.io.File;
import java.nio.file.Files;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;

/**
 * Explorateur de fichiers « à la VLC » : accès direct au stockage (autorisation « Accès à tous les fichiers »).
 * Les dossiers choisis sont mémorisés par leur CHEMIN (ici dans SharedPreferences + côté page) :
 * aucun fichier n'est copié, la lecture se fait en flux via SafWebViewClient (/_file/...).
 */
@CapacitorPlugin(
        name = "StorageAccess",
        permissions = {@Permission(strings = {Manifest.permission.READ_EXTERNAL_STORAGE}, alias = "storage")}
)
public class StoragePlugin extends Plugin {

    static final Set<String> EXT = new HashSet<>(Arrays.asList(
            "mp3", "flac", "wav", "ogg", "oga", "m4a", "aac", "opus", "wma", "mka", "aif", "aiff",
            "mp4", "m4v", "mkv", "webm", "mov", "avi",
            "jpg", "jpeg", "png", "webp", "gif", "avif", "bmp"));

    static boolean media(String name) {
        int i = name.lastIndexOf('.');
        return i > 0 && EXT.contains(name.substring(i + 1).toLowerCase(Locale.ROOT));
    }

    private boolean granted() {
        if (Build.VERSION.SDK_INT >= 30) return Environment.isExternalStorageManager();
        return ContextCompat.checkSelfPermission(getContext(), Manifest.permission.READ_EXTERNAL_STORAGE)
                == PackageManager.PERMISSION_GRANTED;
    }

    /** Date d'ajout du fichier (création) en ms, 0 si indisponible (Android < 8 ou erreur). */
    private long createdMs(File f) {
        if (Build.VERSION.SDK_INT < 26) return 0;
        try {
            return Files.readAttributes(f.toPath(), BasicFileAttributes.class).creationTime().toMillis();
        } catch (Exception e) {
            return 0;
        }
    }

    private JSObject entry(String name, String path) {
        JSObject o = new JSObject();
        o.put("name", name);
        o.put("path", path);
        return o;
    }

    private JSObject buildStatus() {
        JSObject o = new JSObject();
        o.put("sdk", Build.VERSION.SDK_INT);
        o.put("granted", granted());
        File primary = Environment.getExternalStorageDirectory();
        String primaryPath = primary.getAbsolutePath();
        JSArray roots = new JSArray();
        roots.put(entry("Stockage interne", primaryPath));
        File[] ext = getContext().getExternalFilesDirs(null);
        if (ext != null) {
            for (File d : ext) {
                if (d == null) continue;
                String p = d.getAbsolutePath();
                int k = p.indexOf("/Android/data");
                if (k > 0) {
                    String r = p.substring(0, k);
                    if (!r.equals(primaryPath)) roots.put(entry("Carte SD / USB (" + new File(r).getName() + ")", r));
                }
            }
        }
        JSArray shortcuts = new JSArray();
        for (String n : new String[]{"Music", "Download", "Movies", "DCIM", "Pictures", "Documents", "Podcasts"}) {
            File f = new File(primary, n);
            if (f.isDirectory()) shortcuts.put(entry(n, f.getAbsolutePath()));
        }
        o.put("roots", roots);
        o.put("shortcuts", shortcuts);
        return o;
    }

    @PluginMethod
    public void status(PluginCall call) {
        call.resolve(buildStatus());
    }

    /** Ouvre l'écran système « Accès à tous les fichiers » (Android 11+) ou demande la lecture du stockage (avant). */
    @PluginMethod
    public void requestAllFiles(PluginCall call) {
        if (granted()) {
            call.resolve(buildStatus());
            return;
        }
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                Intent i = new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                        Uri.parse("package:" + getContext().getPackageName()));
                startActivityForResult(call, i, "allFilesResult");
            } catch (Exception e) {
                try {
                    startActivityForResult(call, new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION), "allFilesResult");
                } catch (Exception e2) {
                    call.reject("settings");
                }
            }
        } else {
            requestPermissionForAlias("storage", call, "storageCb");
        }
    }

    @ActivityCallback
    private void allFilesResult(PluginCall call, ActivityResult result) {
        if (call != null) call.resolve(buildStatus());
    }

    @PermissionCallback
    private void storageCb(PluginCall call) {
        call.resolve(buildStatus());
    }

    /** Contenu d'un dossier : sous-dossiers + fichiers audio / vidéo / image uniquement. */
    @PluginMethod
    public void list(PluginCall call) {
        String path = call.getString("path");
        if (path == null) { call.reject("path"); return; }
        if (!granted()) { call.reject("permission"); return; }
        File dir;
        try { dir = checkedStorageDir(path); } catch (Exception e) { call.reject(e.getMessage()); return; }
        File[] kids = dir.listFiles();
        if (kids == null) { call.reject(dir.isDirectory() ? "permission" : "introuvable"); return; }
        JSArray dirs = new JSArray();
        JSArray files = new JSArray();
        for (File f : kids) {
            String n = f.getName();
            if (n.startsWith(".")) continue;
            if (f.isDirectory()) {
                dirs.put(entry(n, f.getAbsolutePath()));
            } else if (media(n)) {
                JSObject o = entry(n, f.getAbsolutePath());
                o.put("size", f.length());
                o.put("mod", f.lastModified());
                o.put("ct", createdMs(f));
                files.put(o);
            }
        }
        JSObject r = new JSObject();
        r.put("path", dir.getAbsolutePath());
        File par = dir.getParentFile();
        if (par != null) r.put("parent", par.getAbsolutePath());
        r.put("dirs", dirs);
        r.put("files", files);
        call.resolve(r);
    }

    /** Analyse récursive d'un dossier (aucun contenu lu : noms, tailles, dates). */
    @PluginMethod
    public void scan(PluginCall call) {
        String path = call.getString("path");
        if (path == null || !granted()) { call.reject("permission"); return; }
        File root;
        try { root = checkedStorageDir(path); } catch (Exception e) { call.reject(e.getMessage()); return; }
        JSArray out = new JSArray();
        walk(root, root.getAbsolutePath().length(), out, 0, new java.util.HashSet<>());
        JSObject r = new JSObject();
        r.put("files", out);
        call.resolve(r);
    }

    private File checkedStorageDir(String path) throws Exception {
        if (path == null || path.length() > 4096) throw new Exception("introuvable");
        File dir = new File(path).getCanonicalFile();
        String p = dir.getPath();
        if (!p.equals("/storage") && !p.startsWith("/storage/")) throw new Exception("permission");
        if (!dir.isDirectory()) throw new Exception("introuvable");
        return dir;
    }

    private void walk(File dir, int rootLen, JSArray out, int depth, java.util.Set<String> visited) {
        if (depth > 16 || out.length() >= 200_000) return;
        File canonicalDir;
        try { canonicalDir = dir.getCanonicalFile(); } catch (Exception e) { return; }
        if (!visited.add(canonicalDir.getPath())) return;
        File[] kids = canonicalDir.listFiles();
        if (kids == null) return;
        for (File f : kids) {
            if (out.length() >= 200_000) break;
            String n = f.getName();
            if (n.startsWith(".")) continue;
            try { if (java.nio.file.Files.isSymbolicLink(f.toPath())) continue; } catch (Throwable ignored) { }
            if (f.isDirectory()) {
                walk(f, rootLen, out, depth + 1, visited);
            } else if (media(n)) {
                String abs = f.getAbsolutePath();
                JSObject o = entry(n, abs);
                o.put("rel", abs.substring(Math.min(rootLen + 1, abs.length())));
                o.put("size", f.length());
                o.put("mod", f.lastModified());
                o.put("ct", createdMs(f));
                out.put(o);
            }
        }
    }

    // --- Mémoire native : les dossiers choisis survivent même si les données de la WebView sont effacées ---
    private SharedPreferences prefs() {
        return getContext().getSharedPreferences("glass_prefs", Context.MODE_PRIVATE);
    }

    @PluginMethod
    public void prefGet(PluginCall call) {
        String k = call.getString("key", "");
        if (k == null || !k.matches("[A-Za-z0-9._-]{1,80}")) { call.reject("clé invalide"); return; }
        JSObject r = new JSObject();
        r.put("value", prefs().getString(k, ""));
        call.resolve(r);
    }

    @PluginMethod
    public void prefSet(PluginCall call) {
        String k = call.getString("key", "");
        String v = call.getString("value", "");
        if (k == null || !k.matches("[A-Za-z0-9._-]{1,80}") || (v != null && v.length() > 2_000_000)) {
            call.reject("préférence invalide");
            return;
        }
        SharedPreferences.Editor e = prefs().edit();
        if (v == null || v.isEmpty()) e.remove(k); else e.putString(k, v);
        e.apply();
        call.resolve();
    }
}
