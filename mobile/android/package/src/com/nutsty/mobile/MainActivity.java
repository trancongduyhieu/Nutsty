package com.nutsty.mobile;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.database.Cursor;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.OpenableColumns;
import android.view.View;
import android.view.WindowInsets;
import android.window.BackEvent;
import android.window.OnBackAnimationCallback;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;

import androidx.media3.common.MediaItem;
import androidx.media3.common.MediaMetadata;
import androidx.media3.common.Player;
import androidx.media3.session.MediaController;
import androidx.media3.session.SessionToken;
import com.google.common.util.concurrent.ListenableFuture;
import org.qtproject.qt.android.bindings.QtActivity;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutionException;

public final class MainActivity extends QtActivity implements Player.Listener {
    private static final int OPEN_AUDIO = 31;
    private static final String[] DEMO = {"Blue Hour", "Salt Air", "Last Light"};
    private final Handler handler = new Handler(Looper.getMainLooper());
    private ListenableFuture<MediaController> connection;
    private MediaController player;
    private OnBackInvokedCallback backCallback;
    private boolean visible;
    private boolean nativeReady;
    private boolean connectionFailed;

    private static native void state(int index, boolean playing, long position, long duration,
                                     String title, String artist, String error, boolean liked);
    private final MusicCatalog catalog = new MusicCatalog();
    private static native void catalogReply(int token, String data);

    public void catalogRequest(int token, String kind, String value) {
        runOnUiThread(() -> {
            if (!nativeReady || isDestroyed()) return;
            if (kind.equals("open")) {
                if (!value.matches("[a-zA-Z0-9_-]{11}")) return;
                Uri link = Uri.parse("https://music.youtube.com/watch?v=" + value);
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, link));
                    if (player != null) player.pause();
                    catalogReply(token, "ok");
                } catch (android.content.ActivityNotFoundException | SecurityException error) {
                    catalogReply(token, "");
                }
                return;
            }
            catalog.request(token, kind, value, MainActivity::catalogReply);
        });
    }

    private static native void back(int phase, float progress);
    private static native void insets(float top, float bottom, float fontScale);

    @Override public void onCreate(Bundle saved) {
        super.onCreate(saved);
        SessionToken token = new SessionToken(this, new ComponentName(this, PlaybackService.class));
        connection = new MediaController.Builder(this, token).buildAsync();
        connection.addListener(() -> {
            if (isDestroyed()) return;
            try {
                player = connection.get();
                player.addListener(this);
                if (player.getMediaItemCount() == 0) loadDemo(0, false);
                publish();
            } catch (InterruptedException ex) {
                Thread.currentThread().interrupt();
            } catch (ExecutionException ex) {
                connectionFailed = true;
                publish();
            }
        }, getMainExecutor());
    }

    // Commands originate on the Qt thread. Media3 and Android views belong to the main looper.
    public void command(String action, int value) {
        runOnUiThread(() -> {
            if (isDestroyed()) return;
            if (action.equals("ready")) {
                nativeReady = true;
                publish();
                updateInsets();
            } else if (action.equals("back")) {
                setBackEnabled(value != 0);
            } else if (action.equals("pick")) {
                Intent picker = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .setType("audio/*").addCategory(Intent.CATEGORY_OPENABLE);
                startActivityForResult(picker, OPEN_AUDIO);
            } else if (player != null) {
                switch (action) {
                    case "track":
                        if (value < 0 || value >= DEMO.length) return;
                        if (demoIndex() < 0) loadDemo(value, true);
                        else {
                            player.seekToDefaultPosition(value);
                            player.play();
                        }
                        break;
                    case "toggle":
                        if (player.isPlaying()) player.pause();
                        else {
                            if (player.getPlaybackState() == Player.STATE_IDLE) player.prepare();
                            if (player.getPlaybackState() == Player.STATE_ENDED) player.seekToDefaultPosition();
                            player.play();
                        }
                        break;
                    case "seek": player.seekTo(Math.max(0, value)); break;
                    case "like":
                        MediaItem current = player.getCurrentMediaItem();
                        if (current != null) {
                            getSharedPreferences("likes", MODE_PRIVATE).edit()
                                    .putBoolean(current.mediaId, value != 0).apply();
                        }
                        break;
                    case "previous": player.seekToPrevious(); break;
                    case "next": player.seekToNextMediaItem(); break;
                }
                publish();
            }
        });
    }

    private void loadDemo(int index, boolean play) {
        List<MediaItem> items = new ArrayList<>();
        for (int i = 0; i < DEMO.length; ++i) {
            items.add(new MediaItem.Builder().setMediaId("demo-" + i)
                    .setUri("asset:///demo/track" + i + ".mp3")
                    .setMediaMetadata(new MediaMetadata.Builder()
                            .setTitle(DEMO[i]).setArtist("Nutsty").build()).build());
        }
        player.setMediaItems(items, index, 0);
        player.prepare();
        player.setPlayWhenReady(play);
    }

    @Override public void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (request != OPEN_AUDIO || result != Activity.RESULT_OK || data == null || player == null) return;
        Uri uri = data.getData();
        if (uri == null) return;
        String title = uri.getLastPathSegment();
        try (Cursor cursor = getContentResolver().query(uri, new String[]{OpenableColumns.DISPLAY_NAME},
                null, null, null)) {
            if (cursor != null && cursor.moveToFirst()) title = cursor.getString(0);
        } catch (SecurityException ignored) {
            title = "";
        }
        MediaItem item = new MediaItem.Builder().setMediaId(uri.toString()).setUri(uri)
                .setMediaMetadata(new MediaMetadata.Builder().setTitle(title).build()).build();
        player.setMediaItem(item);
        player.prepare();
        player.play();
    }

    private int demoIndex() {
        MediaItem current = player.getCurrentMediaItem();
        return current != null && current.mediaId.startsWith("demo-") ? player.getCurrentMediaItemIndex() : -1;
    }

    private final Runnable tick = this::publish;

    private void publish() {
        handler.removeCallbacks(tick);
        if (!nativeReady || !visible) return;
        if (connectionFailed) {
            state(-1, false, 0, 0, "", "", "connection", false);
            return;
        }
        if (player == null) return;
        MediaMetadata meta = player.getMediaMetadata();
        MediaItem current = player.getCurrentMediaItem();
        boolean liked = current != null && getSharedPreferences("likes", MODE_PRIVATE)
                .getBoolean(current.mediaId, false);
        state(demoIndex(), player.isPlaying(), player.getCurrentPosition(), Math.max(0, player.getDuration()),
                meta.title == null ? "" : meta.title.toString(), meta.artist == null ? "" : meta.artist.toString(),
                player.getPlayerError() == null ? "" : "playback", liked);
        if (player.isPlaying()) handler.postDelayed(tick, 250);
    }

    @Override public void onEvents(Player player, Player.Events events) { publish(); }

    @SuppressWarnings("deprecation")
    private void updateInsets() {
        View decor = getWindow().getDecorView();
        if (!nativeReady || decor.getRootWindowInsets() == null) return;
        float density = getResources().getDisplayMetrics().density;
        WindowInsets pad = decor.getRootWindowInsets();
        int top, bottom;
        if (Build.VERSION.SDK_INT >= 30) {
            Insets safe = pad.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            top = safe.top;
            bottom = safe.bottom;
        } else {
            top = pad.getSystemWindowInsetTop();
            bottom = pad.getSystemWindowInsetBottom();
        }
        insets(top / density, bottom / density, getResources().getConfiguration().fontScale);
    }

    @Override public void onResume() {
        super.onResume();
        visible = true;
        publish();
        getWindow().getDecorView().post(this::updateInsets);
    }

    @Override public void onPause() {
        visible = false;
        handler.removeCallbacks(tick);
        super.onPause();
    }

    @Override public void onConfigurationChanged(android.content.res.Configuration config) {
        super.onConfigurationChanged(config);
        getWindow().getDecorView().post(this::updateInsets);
    }

    private void setBackEnabled(boolean enabled) {
        if (Build.VERSION.SDK_INT < 33 || enabled == (backCallback != null)) return;
        OnBackInvokedDispatcher dispatcher = getOnBackInvokedDispatcher();
        if (!enabled) {
            dispatcher.unregisterOnBackInvokedCallback(backCallback);
            backCallback = null;
            return;
        }
        if (Build.VERSION.SDK_INT >= 34) {
            backCallback = new OnBackAnimationCallback() {
                @Override public void onBackStarted(BackEvent event) { back(0, 0); }
                @Override public void onBackProgressed(BackEvent event) { back(1, event.getProgress()); }
                @Override public void onBackCancelled() { back(2, 0); }
                @Override public void onBackInvoked() { back(3, 1); }
            };
        } else backCallback = () -> back(3, 1);
        dispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_OVERLAY, backCallback);
    }

    @Override public void onDestroy() {
        catalog.close();
        nativeReady = false;
        handler.removeCallbacks(tick);
        setBackEnabled(false);
        if (player != null) player.removeListener(this);
        if (connection != null) MediaController.releaseFuture(connection);
        super.onDestroy();
    }
}
