package com.glassplayer.app;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.ServiceInfo;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.drawable.Icon;
import android.media.AudioManager;
import android.media.MediaMetadata;
import android.media.session.MediaSession;
import android.media.session.PlaybackState;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.os.SystemClock;
import android.util.Base64;
import android.util.Log;

import androidx.core.content.ContextCompat;

/**
 * Service de premier plan « lecture multimédia » : MediaSession + notification MediaStyle.
 * Affiche titre, pochette et boutons précédent / lecture-pause / suivant dans le volet de notifications,
 * sur l'écran de verrouillage et dans les contrôles média du système (HyperOS compris).
 * Le son lui-même est lu par la WebView ; ce service ne fait que refléter l'état et renvoyer les commandes.
 */
public class MediaPlaybackService extends Service {

    public interface Listener { void onAction(String type, long positionMs); }

    private static final java.util.Set<Listener> LISTENERS =
            java.util.Collections.newSetFromMap(new java.util.concurrent.ConcurrentHashMap<>());
    public static volatile MediaPlaybackService instance;

    public static void addListener(Listener listener) {
        if (listener != null) LISTENERS.add(listener);
    }

    private static final String CHANNEL = "glass_playback";
    private static final int NOTIF_ID = 4711;
    private static final String A_PLAY = "glass.PLAY", A_PAUSE = "glass.PAUSE", A_NEXT = "glass.NEXT",
            A_PREV = "glass.PREV", A_STOP = "glass.STOP";

    private final Handler main = new Handler(Looper.getMainLooper());   // tout l'état est modifié sur ce seul thread
    private MediaSession session;
    private boolean foreground = false;
    private volatile boolean destroyed = false;
    private String title = "", artist = "", album = "";
    private long durationMs = 0, positionMs = 0;
    private long stamp = 0;                 // instant (elapsedRealtime) où positionMs a été mesurée
    private boolean playing = false;
    private Bitmap art = null;
    private String lastArt = "";

    // --- audio focus / sortie audio / veille ---
    private PowerManager.WakeLock wl;
    private boolean noisyRegistered = false;

    private final BroadcastReceiver noisyReceiver = new BroadcastReceiver() {
        @Override public void onReceive(Context c, Intent i) {
            if (AudioManager.ACTION_AUDIO_BECOMING_NOISY.equals(i.getAction())) pauseOutputLost("becoming noisy");
        }
    };

    /** Appelé par le plugin : met à jour le service, en le démarrant si besoin. */
    public static void push(Context c, String title, String artist, String album,
                            long dur, long pos, boolean playing, String artB64) {
        MediaPlaybackService s = instance;
        if (s != null) {
            s.apply(title, artist, album, dur, pos, playing, artB64);
            return;
        }
        Intent i = new Intent(c, MediaPlaybackService.class);
        i.putExtra("title", title).putExtra("artist", artist).putExtra("album", album)
                .putExtra("dur", dur).putExtra("pos", pos).putExtra("playing", playing).putExtra("art", artB64);
        try {
            ContextCompat.startForegroundService(c, i);
        } catch (RuntimeException e) {
            // Android 12+ peut refuser un démarrage de service de premier plan
            // depuis l'arrière-plan : ne jamais planter la lecture pour cela.
            Log.e("GlassPlayer", "démarrage du service média refusé", e);
            emitStatic("error:service média non démarré : " + e.getMessage(), 0);
        }
    }

    /** Crée le canal de notification (idempotent) : appelé dès le lancement de l'application. */
    public static void ensureChannel(Context c) {
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel ch = new NotificationChannel(CHANNEL, "Lecture en cours", NotificationManager.IMPORTANCE_LOW);
            ch.setShowBadge(false);
            ch.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
            c.getSystemService(NotificationManager.class).createNotificationChannel(ch);
        }
    }

    @Override
    @SuppressWarnings("deprecation")
    public void onCreate() {
        super.onCreate();
        ensureChannel(this);
        session = new MediaSession(this, "GlassPlayer");
        session.setFlags(MediaSession.FLAG_HANDLES_MEDIA_BUTTONS | MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS);
        session.setCallback(new MediaSession.Callback() {
            @Override public void onPlay() { emit("play", 0); }
            @Override public void onPause() { emit("pause", 0); }
            @Override public void onSkipToNext() { emit("next", 0); }
            @Override public void onSkipToPrevious() { emit("previous", 0); }
            @Override public void onSeekTo(long pos) { emit("seek", pos); }
            @Override public void onStop() { emit("stop", 0); }
        });
        session.setActive(true);

        // Écouteurs débranchés / enceinte ou casque Bluetooth déconnecté → pause immédiate
        ContextCompat.registerReceiver(this, noisyReceiver,
                new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY), ContextCompat.RECEIVER_NOT_EXPORTED);
        noisyRegistered = true;
        instance = this;
    }

    @Override
    public int onStartCommand(Intent i, int flags, int startId) {
        String a = i == null ? null : i.getAction();
        if (i != null && a == null) {
            apply(i.getStringExtra("title"), i.getStringExtra("artist"), i.getStringExtra("album"),
                    i.getLongExtra("dur", 0), i.getLongExtra("pos", 0), i.getBooleanExtra("playing", false),
                    i.getStringExtra("art"));
        } else if (A_PLAY.equals(a)) emit("play", 0);
        else if (A_PAUSE.equals(a)) emit("pause", 0);
        else if (A_NEXT.equals(a)) emit("next", 0);
        else if (A_PREV.equals(a)) emit("previous", 0);
        else if (A_STOP.equals(a)) emit("stop", 0);
        if (!foreground) {                // jamais de service sans notification
            stopSelf();
        }
        return START_NOT_STICKY;
    }

    private void emit(String type, long pos) { emitStatic(type, pos); }

    private static void emitStatic(String type, long pos) {
        for (Listener listener : LISTENERS) {
            try { listener.onAction(type, pos); } catch (Exception ignored) { }
        }
    }

    /** Peut être appelé depuis n'importe quel thread : l'état n'est modifié que sur le thread principal (ordre garanti). */
    void apply(final String t, final String ar, final String al, final long dur, final long pos,
               final boolean play, final String artB64) {
        if (Looper.myLooper() == Looper.getMainLooper()) applyMain(t, ar, al, dur, pos, play, artB64);
        else main.post(() -> applyMain(t, ar, al, dur, pos, play, artB64));
    }

    private void applyMain(String t, String ar, String al, long dur, long pos, boolean play, String artB64) {
        if (destroyed) return;
        boolean was = playing;
        title = t == null ? "" : t;
        artist = ar == null ? "" : ar;
        album = al == null ? "" : al;
        durationMs = dur;
        positionMs = pos;
        stamp = SystemClock.elapsedRealtime();
        playing = play;
        if (play && !was) {
            // NE PAS demander le focus audio ici : la WebView (Chromium) le demande deja
            // pour l'element <audio>. Une deuxieme demande depuis le service fait perdre
            // le focus a la WebView, qui met la lecture en pause instantanement (boucle
            // play -> pause). Le service se contente de la notification / MediaSession.
        }
        syncWakeLock();
        String a = artB64 == null ? "" : artB64;
        if ("-".equals(a)) a = lastArt;   // pochette inchangée : la page ne renvoie pas le base64
        if (!a.equals(lastArt)) {             // la pochette n'est décodée que si elle a changé
            lastArt = a;
            art = null;
            if (!a.isEmpty() && a.length() <= 2_000_000) {
                try {
                    byte[] b = Base64.decode(a, Base64.DEFAULT);
                    BitmapFactory.Options bounds = new BitmapFactory.Options();
                    bounds.inJustDecodeBounds = true;
                    BitmapFactory.decodeByteArray(b, 0, b.length, bounds);
                    int sample = 1;
                    while (bounds.outWidth / sample > 512 || bounds.outHeight / sample > 512) sample *= 2;
                    BitmapFactory.Options options = new BitmapFactory.Options();
                    options.inSampleSize = sample;
                    art = BitmapFactory.decodeByteArray(b, 0, b.length, options);
                } catch (Throwable ignored) {
                    art = null;
                }
            }
        }
        refresh();
    }

    // ---------- verrou CPU : évite les coupures / grésillements écran éteint ----------
    private void syncWakeLock() {
        try {
            if (playing) {
                if (wl == null) {
                    wl = ((PowerManager) getSystemService(Context.POWER_SERVICE))
                            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "GlassPlayer:playback");
                    wl.setReferenceCounted(false);
                }
                if (!wl.isHeld()) wl.acquire(6 * 60 * 60 * 1000L);  // plafond de sécurité, libéré dès la pause
            } else if (wl != null && wl.isHeld()) {
                wl.release();
            }
        } catch (Exception e) {
            Log.e("GlassPlayer", "wake lock", e);
        }
    }

    // ---------- état cohérent quand la sortie audio disparaît ----------
    private long estimatedPosition() {
        long p = positionMs + (playing ? SystemClock.elapsedRealtime() - stamp : 0);
        return durationMs > 0 ? Math.min(p, durationMs) : p;
    }

    /** Fige l'état « en pause » (position estimée) et met à jour session + notification immédiatement. */
    private void markPaused() {
        positionMs = estimatedPosition();
        stamp = SystemClock.elapsedRealtime();
        playing = false;
        syncWakeLock();
        refresh();
    }

    private void pauseOutputLost(String why) {
        if (!playing) return;                  // évite le double déclenchement (récepteur + callback)
        Log.i("GlassPlayer", "pause automatique : " + why);
        emit("pause", 0);                      // la page coupe le son tout de suite
        markPaused();
    }

    private void refresh() {
        if (destroyed) return;
        try {
            refreshImpl();
        } catch (Exception e) {
            Log.e("GlassPlayer", "notification média", e);
            emit("error:" + e, 0);
            if (!foreground) stopSelf();
        }
    }

    private void refreshImpl() {
        long actions = PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE | PlaybackState.ACTION_PLAY_PAUSE
                | PlaybackState.ACTION_SKIP_TO_NEXT | PlaybackState.ACTION_SKIP_TO_PREVIOUS
                | PlaybackState.ACTION_SEEK_TO | PlaybackState.ACTION_STOP;
        session.setPlaybackState(new PlaybackState.Builder()
                .setActions(actions)
                .setState(playing ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED,
                        positionMs, playing ? 1f : 0f, stamp > 0 ? stamp : SystemClock.elapsedRealtime())
                .build());
        MediaMetadata.Builder mb = new MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, artist)
                .putString(MediaMetadata.METADATA_KEY_ALBUM, album)
                .putLong(MediaMetadata.METADATA_KEY_DURATION, durationMs);
        if (art != null) {
            mb.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, art);
            mb.putBitmap(MediaMetadata.METADATA_KEY_ART, art);
        }
        session.setMetadata(mb.build());

        Intent open = getPackageManager().getLaunchIntentForPackage(getPackageName());
        PendingIntent openPi = open == null ? null
                : PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        Notification.Builder nb = Build.VERSION.SDK_INT >= 26
                ? new Notification.Builder(this, CHANNEL) : new Notification.Builder(this);
        nb.setSmallIcon(android.R.drawable.ic_media_play)
                .setContentTitle(title)
                .setContentText(artist)
                .setContentIntent(openPi)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setOngoing(playing)
                .setShowWhen(false)
                .addAction(action(android.R.drawable.ic_media_previous, "Précédent", A_PREV))
                .addAction(playing ? action(android.R.drawable.ic_media_pause, "Pause", A_PAUSE)
                                   : action(android.R.drawable.ic_media_play, "Lecture", A_PLAY))
                .addAction(action(android.R.drawable.ic_media_next, "Suivant", A_NEXT))
                .setStyle(new Notification.MediaStyle()
                        .setMediaSession(session.getSessionToken())
                        .setShowActionsInCompactView(0, 1, 2));
        if (art != null) nb.setLargeIcon(art);
        Notification n = nb.build();

        if (!foreground) {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK);
            } else {
                startForeground(NOTIF_ID, n);
            }
            foreground = true;
        } else {
            getSystemService(NotificationManager.class).notify(NOTIF_ID, n);
        }
    }

    private Notification.Action action(int icon, String label, String act) {
        PendingIntent pi = PendingIntent.getService(this, act.hashCode(),
                new Intent(this, MediaPlaybackService.class).setAction(act),
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
        return new Notification.Action.Builder(Icon.createWithResource(this, icon), label, pi).build();
    }

    @Override
    public void onTaskRemoved(Intent rootIntent) {
        stopSelf();       // l'application est fermée : on retire la notification
        super.onTaskRemoved(rootIntent);
    }

    @Override
    public void onDestroy() {
        destroyed = true;
        if (instance == this) instance = null;
        try { if (wl != null && wl.isHeld()) wl.release(); } catch (Exception ignored) { }
        if (noisyRegistered) { try { unregisterReceiver(noisyReceiver); } catch (Exception ignored) { } noisyRegistered = false; }
        main.removeCallbacksAndMessages(null);
        if (session != null) { session.setActive(false); session.release(); }
        stopForeground(true);
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) { return null; }
}
