package com.glassplayer.app;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.os.Build;
import android.provider.Settings;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.view.animation.DecelerateInterpolator;

/**
 * Contrôle natif de l'écran de la fenêtre Glass Player.
 *
 * - Luminosité par fenêtre (screenBrightness) : aucune permission spéciale,
 *   aucun réglage système modifié, retour automatique à la luminosité du
 *   système quand la valeur vaut -1.
 * - Écran de veille : FLAG_KEEP_SCREEN_ON empêche Android d'éteindre l'écran
 *   tant que Glass Player est au premier plan, et le mode immersif masque
 *   les barres système pour ne laisser que le diaporama.
 */
final class ScreenControl {
    private static ValueAnimator animator;

    private ScreenControl() { }

    static void setBrightness(final Activity activity, final float value, final int durationMs) {
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            Window window = activity.getWindow();
            WindowManager.LayoutParams lp = window.getAttributes();
            float safeValue = Float.isNaN(value) || Float.isInfinite(value) ? -1f : value;
            float target = safeValue < 0
                    ? WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    : Math.max(0.01f, Math.min(1f, safeValue));

            if (animator != null) {
                animator.cancel();
                animator = null;
            }

            if (durationMs <= 0) {
                lp.screenBrightness = target;
                window.setAttributes(lp);
                return;
            }

            float system = systemBrightness(activity);
            float start = lp.screenBrightness < 0 ? system : lp.screenBrightness;
            float end = target < 0 ? system : target;
            if (Math.abs(start - end) < 0.001f) {
                lp.screenBrightness = target;
                window.setAttributes(lp);
                return;
            }

            animator = ValueAnimator.ofFloat(start, end);
            animator.setDuration(Math.max(0, Math.min(5000, durationMs)));
            animator.setInterpolator(new DecelerateInterpolator());
            animator.addUpdateListener(animation -> {
                WindowManager.LayoutParams current = window.getAttributes();
                current.screenBrightness = (Float) animation.getAnimatedValue();
                window.setAttributes(current);
            });
            animator.addListener(new android.animation.AnimatorListenerAdapter() {
                private boolean cancelled;

                @Override
                public void onAnimationCancel(android.animation.Animator animation) {
                    cancelled = true;
                }

                @Override
                public void onAnimationEnd(android.animation.Animator animation) {
                    if (!cancelled) {
                        WindowManager.LayoutParams current = window.getAttributes();
                        current.screenBrightness = target;
                        window.setAttributes(current);
                    }
                    if (animator == animation) animator = null;
                }
            });
            animator.start();
        });
    }

    private static float systemBrightness(Activity activity) {
        try {
            int raw = Settings.System.getInt(
                    activity.getContentResolver(), Settings.System.SCREEN_BRIGHTNESS, 128);
            return Math.max(0.01f, Math.min(1f, raw / 255f));
        } catch (Exception ignored) {
            return 0.5f;
        }
    }

    static void setKeepScreenOn(final Activity activity, final boolean enabled) {
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            Window window = activity.getWindow();
            if (enabled) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            }
            setImmersive(activity, enabled);
        });
    }

    private static void setImmersive(Activity activity, boolean enabled) {
        Window window = activity.getWindow();
        View decor = window.getDecorView();
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController controller = window.getInsetsController();
            if (controller == null) return;
            if (enabled) {
                controller.setSystemBarsBehavior(
                        WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
                controller.hide(WindowInsets.Type.statusBars() | WindowInsets.Type.navigationBars());
            } else {
                controller.show(WindowInsets.Type.statusBars() | WindowInsets.Type.navigationBars());
            }
        } else {
            decor.setSystemUiVisibility(enabled
                    ? View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                            | View.SYSTEM_UI_FLAG_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    : View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
        }
    }
}
