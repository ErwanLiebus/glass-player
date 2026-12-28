package com.glassplayer.app;

import android.content.ContentResolver;
import android.content.Context;
import android.content.res.AssetFileDescriptor;
import android.net.Uri;
import android.util.Base64;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebView;

import com.getcapacitor.Bridge;
import com.getcapacitor.BridgeWebViewClient;

import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FilterInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;

/**
 * Sert à la WebView, en flux (avec Range) et sans aucune copie :
 *   https://localhost/_file/<chemin en base64>/<nom>   → fichier du stockage (explorateur)
 *   https://localhost/_saf/<uri en base64>/<nom>       → document choisi via le sélecteur Android (SAF)
 */
public class SafWebViewClient extends BridgeWebViewClient {
    private final Context ctx;

    public SafWebViewClient(Bridge bridge) {
        super(bridge);
        this.ctx = bridge.getContext();
    }

    @Override
    public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
        Uri url = request.getUrl();
        String path = url.getPath();
        boolean local = "https".equalsIgnoreCase(url.getScheme())
                && "localhost".equalsIgnoreCase(url.getHost())
                && ("GET".equalsIgnoreCase(request.getMethod()) || "HEAD".equalsIgnoreCase(request.getMethod()));
        if (local && path != null) {
            try {
                if (path.startsWith("/_saf/")) return serveSaf(request, path.substring(6));
                if (path.startsWith("/_file/")) return serveFile(request, path.substring(7));
            } catch (Exception e) {
                return status(404, "Not Found");
            }
        }
        return super.shouldInterceptRequest(view, request);
    }

    private interface Opener { InputStream open(long start) throws IOException; }

    private static String decode(String rest) {
        int slash = rest.indexOf('/');
        String b64 = slash >= 0 ? rest.substring(0, slash) : rest;
        return new String(Base64.decode(b64, Base64.URL_SAFE | Base64.NO_WRAP | Base64.NO_PADDING), StandardCharsets.UTF_8);
    }

    private WebResourceResponse serveFile(WebResourceRequest request, String rest) throws IOException {
        File f = new File(decode(rest)).getCanonicalFile();
        String p = f.getPath();
        if (!p.startsWith("/storage/") || !StoragePlugin.media(f.getName())) return status(403, "Forbidden");
        if (!f.isFile()) return status(404, "Not Found");
        final File file = f;
        return respond(request, file.length(), mimeOf(file.getName()), start -> {
            FileInputStream in = new FileInputStream(file);
            in.getChannel().position(start);
            return in;
        });
    }

    private WebResourceResponse serveSaf(WebResourceRequest request, String rest) throws IOException {
        Uri uri = Uri.parse(decode(rest));
        if (!"content".equals(uri.getScheme())) return status(403, "Forbidden");
        ContentResolver cr = ctx.getContentResolver();
        String mime = cr.getType(uri);
        if (mime == null) mime = "application/octet-stream";
        final AssetFileDescriptor afd = cr.openAssetFileDescriptor(uri, "r");
        if (afd == null) return status(404, "Not Found");
        long total = afd.getLength();
        if (total < 0) total = afd.getParcelFileDescriptor().getStatSize();
        return respond(request, total, mime, start -> {
            FileInputStream in = afd.createInputStream();
            long skip = start;
            while (skip > 0) {
                long k = in.skip(skip);
                if (k <= 0) break;
                skip -= k;
            }
            return in;
        });
    }

    private static String header(WebResourceRequest req, String name) {
        for (Map.Entry<String, String> e : req.getRequestHeaders().entrySet()) {
            if (e.getKey().equalsIgnoreCase(name)) return e.getValue();
        }
        return null;
    }

    private WebResourceResponse respond(WebResourceRequest req, long total, String mime, Opener opener) throws IOException {
        long start = 0, end = total > 0 ? total - 1 : -1;
        boolean partial = false;
        String range = header(req, "Range");
        if (range != null && range.startsWith("bytes=") && total > 0) {
            String spec = range.substring(6).trim();
            if (!spec.contains(",")) {
                String[] p = spec.split("-", 2);
                try {
                    if (p.length == 2 && !p[0].isEmpty()) {
                        start = Long.parseLong(p[0]);
                        end = p[1].isEmpty() ? total - 1 : Math.min(Long.parseLong(p[1]), total - 1);
                    } else if (p.length == 2 && !p[1].isEmpty()) {
                        long suffix = Long.parseLong(p[1]);
                        if (suffix <= 0) return status(416, "Range Not Satisfiable");
                        start = Math.max(0, total - suffix);
                        end = total - 1;
                    } else {
                        start = 0;
                        end = total - 1;
                    }
                    if (start < 0 || start >= total || end < start) {
                        return status(416, "Range Not Satisfiable");
                    }
                    partial = true;
                } catch (NumberFormatException ignored) {
                    start = 0;
                    end = total - 1;
                    partial = false;
                }
            }
        }

        InputStream in = opener.open(start);
        long len = total > 0 ? end - start + 1 : -1;

        Map<String, String> h = new HashMap<>();
        h.put("Accept-Ranges", "bytes");
        h.put("Access-Control-Allow-Origin", "https://localhost");
        h.put("Cache-Control", "no-store");
        if (len >= 0) h.put("Content-Length", String.valueOf(len));
        if (partial) h.put("Content-Range", "bytes " + start + "-" + end + "/" + total);

        InputStream body = len >= 0 ? new Bounded(in, len) : in;
        return new WebResourceResponse(mime, null, partial ? 206 : 200, partial ? "Partial Content" : "OK", h, body);
    }

    private static String mimeOf(String name) {
        int i = name.lastIndexOf('.');
        String e = i < 0 ? "" : name.substring(i + 1).toLowerCase(Locale.ROOT);
        switch (e) {
            case "mp3": return "audio/mpeg";
            case "flac": return "audio/flac";
            case "wav": return "audio/wav";
            case "ogg": case "oga": return "audio/ogg";
            case "m4a": return "audio/mp4";
            case "aac": return "audio/aac";
            case "opus": return "audio/opus";
            case "wma": return "audio/x-ms-wma";
            case "mka": return "audio/x-matroska";
            case "aif": case "aiff": return "audio/aiff";
            case "mp4": case "m4v": return "video/mp4";
            case "webm": return "video/webm";
            case "mkv": return "video/x-matroska";
            case "mov": return "video/quicktime";
            case "avi": return "video/x-msvideo";
            case "jpg": case "jpeg": return "image/jpeg";
            case "png": return "image/png";
            case "webp": return "image/webp";
            case "gif": return "image/gif";
            case "avif": return "image/avif";
            case "bmp": return "image/bmp";
            default: return "application/octet-stream";
        }
    }

    private WebResourceResponse status(int code, String reason) {
        return new WebResourceResponse("text/plain", "utf-8", code, reason, new HashMap<String, String>(), new ByteArrayInputStream(new byte[0]));
    }

    /** Limite la lecture à `left` octets. */
    private static class Bounded extends FilterInputStream {
        private long left;
        Bounded(InputStream in, long left) { super(in); this.left = left; }
        @Override public int read() throws IOException {
            if (left <= 0) return -1;
            int b = super.read();
            if (b >= 0) left--;
            return b;
        }
        @Override public int read(byte[] buf, int off, int n) throws IOException {
            if (left <= 0) return -1;
            int r = super.read(buf, off, (int) Math.min(n, left));
            if (r > 0) left -= r;
            return r;
        }
    }
}
