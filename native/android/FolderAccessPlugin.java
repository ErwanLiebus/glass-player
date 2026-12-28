package com.glassplayer.app;

import android.app.Activity;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.provider.DocumentsContract;
import android.provider.DocumentsContract.Document;

import androidx.activity.result.ActivityResult;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.annotation.ActivityCallback;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.PluginMethod;

/**
 * Choix d'un dossier via le sélecteur système (Storage Access Framework).
 * Seule l'URI du dossier est mémorisée (permission persistante) : aucun fichier n'est copié.
 */
@CapacitorPlugin(name = "FolderAccess")
public class FolderAccessPlugin extends Plugin {

    @PluginMethod
    public void pick(PluginCall call) {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE);
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                | Intent.FLAG_GRANT_PREFIX_URI_PERMISSION);
        startActivityForResult(call, i, "pickResult");
    }

    @ActivityCallback
    private void pickResult(PluginCall call, ActivityResult result) {
        if (call == null) return;
        JSObject out = new JSObject();
        Intent data = result.getData();
        if (result.getResultCode() == Activity.RESULT_OK && data != null && data.getData() != null) {
            Uri tree = data.getData();
            try {
                getContext().getContentResolver()
                        .takePersistableUriPermission(tree, Intent.FLAG_GRANT_READ_URI_PERMISSION);
            } catch (SecurityException ignored) {
                // Certains fournisseurs SAF ne donnent pas de permission persistante :
                // le dossier reste utilisable pendant la session.
            }
            String id = DocumentsContract.getTreeDocumentId(tree);
            String name = id.contains(":") ? id.substring(id.lastIndexOf(':') + 1) : id;
            if (name.contains("/")) name = name.substring(name.lastIndexOf('/') + 1);
            out.put("uri", tree.toString());
            out.put("name", name.isEmpty() ? "Stockage" : name);
        }
        call.resolve(out); // sans "uri" si l'utilisateur a annulé
    }

    @PluginMethod
    public void list(PluginCall call) {
        String s = call.getString("uri");
        if (s == null) { call.reject("uri manquante"); return; }
        Uri tree = Uri.parse(s);
        JSArray files = new JSArray();
        try {
            walk(tree, DocumentsContract.getTreeDocumentId(tree), "", files, 0);
        } catch (SecurityException e) {
            call.reject("permission");
            return;
        } catch (Exception e) {
            call.reject(String.valueOf(e.getMessage()));
            return;
        }
        JSObject r = new JSObject();
        r.put("files", files);
        call.resolve(r);
    }

    private void walk(Uri tree, String docId, String rel, JSArray out, int depth) {
        if (depth > 16 || out.length() >= 200_000) return;
        Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, docId);
        String[] cols = {
                Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE,
                Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED
        };
        try (Cursor c = getContext().getContentResolver().query(children, cols, null, null, null)) {
            if (c == null) return;
            while (c.moveToNext()) {
                if (out.length() >= 200_000) return;
                String id = c.getString(0), name = c.getString(1), mime = c.getString(2);
                if (id == null || name == null) continue;
                if (Document.MIME_TYPE_DIR.equals(mime)) {
                    walk(tree, id, rel + name + "/", out, depth + 1);
                } else {
                    JSObject o = new JSObject();
                    o.put("name", name);
                    o.put("rel", rel + name);
                    o.put("mime", mime == null ? "" : mime);
                    o.put("size", c.getLong(3));
                    o.put("mod", c.getLong(4));
                    o.put("uri", DocumentsContract.buildDocumentUriUsingTree(tree, id).toString());
                    out.put(o);
                }
            }
        }
    }
}
