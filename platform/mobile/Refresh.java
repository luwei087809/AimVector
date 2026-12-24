package org.aimbridge.display;

import android.app.Activity;
import android.os.Build;
import android.view.Display;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.util.Log;
import java.lang.ref.WeakReference;

/** Android UI-thread adapter. No system settings or privileges are needed. */
public final class Refresh implements SurfaceHolder.Callback {
    private static final Refresh INSTANCE = new Refresh();
    private WeakReference<SurfaceHolder> bound = new WeakReference<>(null);
    private float requested;
    private static volatile float available;

    private Refresh() {}

    public static float peakHz() { return available; }

    public static void request(Activity activity, int fps) {
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            if (activity.isFinishing() || activity.isDestroyed()) return;
            try {
                INSTANCE.apply(activity, fps);
            } catch (RuntimeException e) {
                Log.w("AimVector", "Display preference unavailable", e);
            }
        });
    }

    // Prefer an exact match, then the lowest sufficient mode, then the fastest.
    // Small rounding errors such as 119.88 Hz must not jump to a higher mode.
    static boolean better(float candidate, float current, int target) {
        if (target == 0) return candidate > current;
        if (current < target - 0.5f) return candidate > current;
        return candidate >= target - 0.5f && candidate < current;
    }

    @SuppressWarnings("deprecation")
    private void apply(Activity activity, int fps) {
        Window window = activity.getWindow();
        Display display = activity.getWindowManager().getDefaultDisplay();
        Display.Mode active = display.getMode();
        Display.Mode best = active;
        float peak = active.getRefreshRate();
        for (Display.Mode m : display.getSupportedModes()) {
            if (m.getPhysicalWidth() != active.getPhysicalWidth()
                    || m.getPhysicalHeight() != active.getPhysicalHeight()) continue;
            peak = Math.max(peak, m.getRefreshRate());
            if (better(m.getRefreshRate(), best.getRefreshRate(), fps)) best = m;
        }
        available = peak;
        // Some OS policies report only 60 Hz until a high frame rate is requested.
        // Don't pin such a display to its low mode.
        boolean filtered = peak < 61f && (fps == 0 || fps > 60);
        requested = fps == 0 ? (filtered ? 165f : peak) : fps;
        WindowManager.LayoutParams attrs = window.getAttributes();
        int id = filtered ? 0 : best.getModeId();
        float rate = filtered ? requested : best.getRefreshRate();
        if (attrs.preferredDisplayModeId != id || attrs.preferredRefreshRate != rate) {
            attrs.preferredDisplayModeId = id;
            attrs.preferredRefreshRate = rate;
            window.setAttributes(attrs);
        }
        SurfaceView view = findSurface(window.getDecorView());
        if (view == null) return;
        SurfaceHolder holder = view.getHolder();
        SurfaceHolder previous = bound.get();
        if (previous != holder) {
            if (previous != null) previous.removeCallback(this);
            bound = new WeakReference<>(holder);
            holder.addCallback(this);
        }
        hint(holder);
    }

    private static SurfaceView findSurface(View view) {
        if (view instanceof SurfaceView) return (SurfaceView) view;
        if (view instanceof ViewGroup) {
            ViewGroup group = (ViewGroup) view;
            for (int i = 0; i < group.getChildCount(); i++) {
                SurfaceView result = findSurface(group.getChildAt(i));
                if (result != null) return result;
            }
        }
        return null;
    }

    private void hint(SurfaceHolder holder) {
        if (Build.VERSION.SDK_INT < 30 || holder != bound.get()) return;
        Surface surface = holder.getSurface();
        if (surface == null || !surface.isValid()) return;
        try {
            if (Build.VERSION.SDK_INT >= 31) {
                surface.setFrameRate(requested, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT,
                        Surface.CHANGE_FRAME_RATE_ALWAYS);
            } else {
                surface.setFrameRate(requested, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
            }
        } catch (RuntimeException e) {
            Log.w("AimVector", "Frame rate hint unavailable", e);
        }
    }

    @Override public void surfaceCreated(SurfaceHolder holder) { hint(holder); }
    @Override public void surfaceChanged(SurfaceHolder holder, int f, int w, int h) { hint(holder); }
    @Override public void surfaceDestroyed(SurfaceHolder holder) {}
}
