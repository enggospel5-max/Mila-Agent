package com.mila.agent;

import android.content.Context;
import android.graphics.Bitmap;
import android.util.Base64;
import org.json.JSONObject;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;

/** Optional remote image recognition against a user-configured HTTPS endpoint. */
final class OnlineRecognitionClient {
    interface Callback { void done(JSONObject result, String error); }
    private OnlineRecognitionClient() { }

    static JSONObject recognize(Context context, Bitmap frame, String prompt) throws Exception {
        if (frame == null || frame.isRecycled()) throw new IllegalStateException("No current screen frame; start screen recognition first");
        String endpoint = SecurePrefs.get(context, "online_recognition_endpoint", "").trim();
        if (!endpoint.startsWith("https://")) throw new IllegalStateException("Configure an HTTPS recognition endpoint in Settings first");
        String token = SecurePrefs.get(context, "online_recognition_token", "").trim();
        ByteArrayOutputStream jpeg = new ByteArrayOutputStream();
        if (!frame.compress(Bitmap.CompressFormat.JPEG, 72, jpeg)) throw new IllegalStateException("Could not encode the captured screen");
        byte[] imageBytes = jpeg.toByteArray();
        if (imageBytes.length > 6 * 1024 * 1024) throw new IllegalStateException("Captured image is too large for the remote recognition request");

        JSONObject payload = new JSONObject()
                .put("prompt", prompt == null ? "" : prompt)
                .put("image_base64", Base64.encodeToString(imageBytes, Base64.NO_WRAP))
                .put("image_mime_type", "image/jpeg")
                .put("screen_width", frame.getWidth())
                .put("screen_height", frame.getHeight())
                .put("response_format", new JSONObject()
                        .put("found", "boolean")
                        .put("text", "string")
                        .put("x", "number")
                        .put("y", "number")
                        .put("confidence", "number"));

        HttpURLConnection connection = null;
        try {
            connection = (HttpURLConnection) new URL(endpoint).openConnection();
            connection.setRequestMethod("POST");
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(25000);
            connection.setInstanceFollowRedirects(false);
            connection.setDoOutput(true);
            connection.setRequestProperty("Content-Type", "application/json; charset=utf-8");
            connection.setRequestProperty("Accept", "application/json");
            connection.setRequestProperty("X-Mila-Recognition-Protocol", "1");
            if (!token.isEmpty()) connection.setRequestProperty("Authorization", "Bearer " + token);
            byte[] body = payload.toString().getBytes(StandardCharsets.UTF_8);
            connection.setFixedLengthStreamingMode(body.length);
            try (OutputStream out = connection.getOutputStream()) { out.write(body); }
            int status = connection.getResponseCode();
            InputStream in = status >= 200 && status < 300 ? connection.getInputStream() : connection.getErrorStream();
            if (in == null) throw new IllegalStateException("Remote recognition returned HTTP " + status);
            ByteArrayOutputStream response = new ByteArrayOutputStream();
            byte[] buffer = new byte[8192]; int total = 0, read;
            try (InputStream input = in) {
                while ((read = input.read(buffer)) != -1) {
                    total += read;
                    if (total > 256 * 1024) throw new IllegalStateException("Remote recognition response exceeded 256 KB");
                    response.write(buffer, 0, read);
                }
            }
            String text = response.toString("UTF-8");
            if (status < 200 || status >= 300) throw new IllegalStateException("Remote recognition failed with HTTP " + status + ": " + text.substring(0, Math.min(180, text.length())));
            JSONObject result = new JSONObject(text);
            if (!result.has("found") && !result.has("success")) throw new IllegalStateException("Endpoint response must include a boolean 'found' field");
            return result;
        } finally {
            if (connection != null) connection.disconnect();
            java.util.Arrays.fill(imageBytes, (byte) 0);
        }
    }
}
