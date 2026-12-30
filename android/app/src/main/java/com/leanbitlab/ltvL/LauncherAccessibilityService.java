package com.leanbitlab.ltvL;

import android.accessibilityservice.AccessibilityService;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.KeyEvent;

public class LauncherAccessibilityService extends AccessibilityService {
    private static final long BOOT_WINDOW_MS = 3 * 60 * 1000;
    private boolean dreaming;
    private final Handler handler = new Handler(Looper.getMainLooper());

    // The switch in Panorama TV settings; shared_preferences adds the "flutter." prefix.
    private boolean replacesHome() {
        return getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getBoolean("flutter.homeButton", false);
    }

    private void openHome() {
        Intent intent = new Intent(this, MainActivity.class);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        intent.putExtra("home", true);
        startActivity(intent);
    }

    private final BroadcastReceiver dreamReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            dreaming = Intent.ACTION_DREAMING_STARTED.equals(intent.getAction());
        }
    };

    @Override
    protected void onServiceConnected() {
        IntentFilter filter = new IntentFilter(Intent.ACTION_DREAMING_STARTED);
        filter.addAction(Intent.ACTION_DREAMING_STOPPED);
        registerReceiver(dreamReceiver, filter);
        if (replacesHome() && SystemClock.elapsedRealtime() < BOOT_WINDOW_MS) {
            // The stock launcher starts at about the same time and must not end up on top.
            handler.postDelayed(this::openHome, 4000);
        }
    }

    @Override
    public boolean onUnbind(Intent intent) {
        handler.removeCallbacksAndMessages(null);
        unregisterReceiver(dreamReceiver);
        return super.onUnbind(intent);
    }

    @Override
    public void onAccessibilityEvent(android.view.accessibility.AccessibilityEvent event) {
        // Not used
    }

    @Override
    public void onInterrupt() {
        // Not used
    }

    @Override
    protected boolean onKeyEvent(KeyEvent event) {
        if (event.getKeyCode() == KeyEvent.KEYCODE_HOME && replacesHome()) {
            if (event.getAction() == KeyEvent.ACTION_DOWN) {
                // A consumed Home never wakes the screensaver, which would stay on top of us.
                if (dreaming && event.getRepeatCount() == 0) {
                    performGlobalAction(GLOBAL_ACTION_BACK);
                }
                openHome();
            }
            return true; // Consume Home key event
        }
        return super.onKeyEvent(event);
    }
}
