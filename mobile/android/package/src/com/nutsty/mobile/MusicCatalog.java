package com.nutsty.mobile;

import android.os.Handler;
import android.os.Looper;
import android.util.Base64;
import android.util.LruCache;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.HashMap;
import java.util.HashSet;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.ThreadPoolExecutor;

// Guest catalog only. Never request playback URLs or send account data.
final class MusicCatalog {
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final ThreadPoolExecutor workers = (ThreadPoolExecutor) Executors.newFixedThreadPool(4);
    private final HashMap<Integer, Future<?>> jobs = new HashMap<>();
    private final LruCache<String, String> art = new LruCache<>(2 * 1024 * 1024) {
        @Override protected int sizeOf(String key, String value) { return value.length() * 2; }
    };

    interface Reply { void send(int token, String data); }

    void request(int token, String kind, String value, Reply reply) {
        Future<?> previous = jobs.remove(token);
        if (previous != null) {
            previous.cancel(true);
            workers.purge();
        }
        if (kind.equals("cancel") || workers.isShutdown()) return;
        jobs.put(token, workers.submit(() -> {
            String result = "";
            try {
                result = kind.equals("songs") ? search(value) : artwork(value);
            } catch (IOException | JSONException | IllegalArgumentException ignored) {
                // Empty response is a transport / schema failure, [] is a valid empty result.
            }
            if (Thread.currentThread().isInterrupted()) return;
            String data = result;
            ui.post(() -> {
                if (jobs.remove(token) != null) reply.send(token, data);
            });
        }));
    }

    void close() {
        jobs.clear();
        workers.shutdownNow();
        art.evictAll();
    }

    private static byte[] fetch(URL url, byte[] body, int limit) throws IOException {
        HttpURLConnection conn = (HttpURLConnection) url.openConnection();
        try {
            conn.setConnectTimeout(6000);
            conn.setReadTimeout(8000);
            conn.setInstanceFollowRedirects(false);
            if (body != null) {
                conn.setDoOutput(true);
                conn.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                conn.setRequestProperty("Origin", "https://music.youtube.com");
                try (OutputStream out = conn.getOutputStream()) { out.write(body); }
            }
            if (conn.getResponseCode() != 200) throw new IOException();
            try (InputStream in = conn.getInputStream(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
                byte[] buffer = new byte[8192];
                for (int n; (n = in.read(buffer)) != -1;) {
                    if (Thread.currentThread().isInterrupted() || out.size() + n > limit) throw new IOException();
                    out.write(buffer, 0, n);
                }
                return out.toByteArray();
            }
        } finally {
            conn.disconnect();
        }
    }

    private String artwork(String value) throws IOException {
        String cached = art.get(value);
        if (cached != null) return cached;
        URL url = new URL(value);
        String host = url.getHost();
        if (!url.getProtocol().equals("https") || !(host.endsWith(".googleusercontent.com")
                || host.endsWith(".ytimg.com") || host.endsWith(".ggpht.com"))) throw new IOException();
        byte[] bytes = fetch(url, null, 256 * 1024);
        String data = "data:image/jpeg;base64," + Base64.encodeToString(bytes, Base64.NO_WRAP);
        art.put(value, data);
        return data;
    }

    private static String search(String value) throws JSONException, IOException {
        String date = LocalDate.now().format(DateTimeFormatter.BASIC_ISO_DATE);
        JSONObject client = new JSONObject().put("clientName", "WEB_REMIX")
                .put("clientVersion", "1." + date + ".01.00").put("hl", "vi").put("gl", "VN");
        JSONObject body = new JSONObject().put("context", new JSONObject().put("client", client))
                .put("query", value).put("params", "EgWKAQIIAWoMEA4QChADEAQQCRAF");
        byte[] data = fetch(new URL("https://music.youtube.com/youtubei/v1/search?prettyPrint=false"),
                body.toString().getBytes(StandardCharsets.UTF_8), 2 * 1024 * 1024);
        return parse(new JSONObject(new String(data, StandardCharsets.UTF_8))).toString();
    }

    private static JSONArray runs(JSONObject row, int column) throws JSONException {
        return row.getJSONArray("flexColumns").getJSONObject(column)
                .getJSONObject("musicResponsiveListItemFlexColumnRenderer").getJSONObject("text").getJSONArray("runs");
    }

    static JSONArray parse(JSONObject response) throws JSONException {
        JSONArray sections = response.getJSONObject("contents").getJSONObject("tabbedSearchResultsRenderer")
                .getJSONArray("tabs").getJSONObject(0).getJSONObject("tabRenderer").getJSONObject("content")
                .getJSONObject("sectionListRenderer").getJSONArray("contents");
        JSONArray songs = new JSONArray();
        HashSet<String> ids = new HashSet<>();
        for (int i = 0; i < sections.length(); i++) {
            JSONObject shelf = sections.getJSONObject(i).optJSONObject("musicShelfRenderer");
            if (shelf == null) continue;
            JSONArray rows = shelf.getJSONArray("contents");
            for (int j = 0; j < rows.length() && songs.length() < 20; j++) {
                try {
                    JSONObject row = rows.getJSONObject(j).getJSONObject("musicResponsiveListItemRenderer");
                    String id = row.getJSONObject("playlistItemData").getString("videoId");
                    String title = runs(row, 0).getJSONObject(0).getString("text");
                    if (!id.matches("[a-zA-Z0-9_-]{11}") || title.isEmpty() || !ids.add(id)) continue;
                    JSONObject song = new JSONObject().put("id", id).put("title", title);
                    songs.put(song);
                    JSONArray artists = runs(row, 1);
                    song.put("artist", artists.getJSONObject(0).optString("text"));
                    JSONArray thumbs = row.getJSONObject("thumbnail").getJSONObject("musicThumbnailRenderer")
                            .getJSONObject("thumbnail").getJSONArray("thumbnails");
                    for (int k = 0; k < thumbs.length(); ++k) {
                        JSONObject thumb = thumbs.getJSONObject(k);
                        song.put("art", thumb.getString("url"));
                        if (thumb.optInt("width") >= 120) break;
                    }
                } catch (JSONException ignored) {
                    // Skip non-song renderers and tolerate missing cover or artist.
                }
            }
        }
        return songs;
    }
}
