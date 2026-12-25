package com.mila.agent;

import android.content.Context;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.URL;
import java.nio.charset.StandardCharsets;

import javax.net.ssl.HttpsURLConnection;

/** Optional HTTPS chat-completions client. Credentials remain in Android Keystore-backed SecurePrefs. */
final class AiChatClient {
    private static final String ENDPOINT_KEY = "ai_chat_endpoint";
    private static final String MODEL_KEY = "ai_chat_model";
    private static final String TOKEN_KEY = "ai_chat_token";
    private static final int MAX_REQUEST_BYTES = 128 * 1024;
    private static final int MAX_RESPONSE_BYTES = 512 * 1024;

    private AiChatClient() { }

    static JSONObject settings(Context context) {
        JSONObject result = new JSONObject();
        String endpoint = SecurePrefs.get(context, ENDPOINT_KEY, "");
        String model = SecurePrefs.get(context, MODEL_KEY, "");
        String token = SecurePrefs.get(context, TOKEN_KEY, "");
        try {
            result.put("endpoint", endpoint);
            result.put("model", model);
            result.put("tokenConfigured", !token.isEmpty());
            result.put("configured", endpoint.startsWith("https://") && !model.isEmpty());
        } catch (JSONException ignored) { }
        return result;
    }

    static JSONObject saveSettings(Context context, String endpoint, String model, String token) throws Exception {
        String cleanEndpoint = endpoint == null ? "" : endpoint.trim();
        String cleanModel = model == null ? "" : model.trim();
        String cleanToken = token == null ? "" : token.trim();
        if (!cleanEndpoint.startsWith("https://")) throw new IllegalArgumentException("Use an HTTPS chat-completions endpoint.");
        URL parsed = new URL(cleanEndpoint);
        if (!"https".equalsIgnoreCase(parsed.getProtocol()) || parsed.getHost() == null || parsed.getHost().isEmpty()) {
            throw new IllegalArgumentException("The AI endpoint URL is invalid.");
        }
        if (cleanModel.isEmpty()) throw new IllegalArgumentException("Enter a model name.");
        if (cleanEndpoint.length() > 2048 || cleanModel.length() > 160 || cleanToken.length() > 8192) {
            throw new IllegalArgumentException("One of the AI settings is too long.");
        }
        SecurePrefs.put(context, ENDPOINT_KEY, cleanEndpoint);
        SecurePrefs.put(context, MODEL_KEY, cleanModel);
        if (!cleanToken.isEmpty()) SecurePrefs.put(context, TOKEN_KEY, cleanToken);
        return settings(context);
    }

    static JSONObject clearSettings(Context context) {
        SecurePrefs.remove(context, ENDPOINT_KEY);
        SecurePrefs.remove(context, MODEL_KEY);
        SecurePrefs.remove(context, TOKEN_KEY);
        return settings(context);
    }

    static JSONObject complete(Context context, String prompt, JSONObject task, JSONArray actionCatalog) throws Exception {
        String endpoint = SecurePrefs.get(context, ENDPOINT_KEY, "").trim();
        String model = SecurePrefs.get(context, MODEL_KEY, "").trim();
        String token = SecurePrefs.get(context, TOKEN_KEY, "").trim();
        if (!endpoint.startsWith("https://")) throw new IllegalStateException("Configure an HTTPS AI endpoint in AI Chat settings first.");
        if (model.isEmpty()) throw new IllegalStateException("Choose an AI model in AI Chat settings first.");
        if (prompt == null || prompt.trim().isEmpty()) throw new IllegalArgumentException("Enter an automation request.");
        if (prompt.length() > 6000) throw new IllegalArgumentException("Keep the request under 6,000 characters.");

        JSONObject safeTask = task == null ? new JSONObject() : task;
        JSONArray catalog = actionCatalog == null ? new JSONArray() : actionCatalog;
        String system = "You are Mila Agent's automation planner. Return exactly one JSON object, with no markdown. " +
                "Required shape: {\"reply\":\"brief user-facing reply\",\"task\":{\"name\":\"task name\",\"steps\":[{\"type\":\"EXACT_CATALOG_TYPE\",\"enabled\":true}]}}. " +
                "Use only exact action type values from the supplied action catalogue. Preserve the current task's intent and settings when editing it. " +
                "Never invent X/Y coordinates, resource IDs, package names, app identities, screen text, image templates, colours, or selected targets. " +
                "For any action that needs a screen target and no reliable target is already present in the current task, set enabled=false and add needs_target=true. " +
                "Do not claim that a target has been selected. Do not include code, shell commands, or arbitrary executable expressions. " +
                "Prefer a small ordered list of real actions. If the request is unclear or unsafe, explain the limitation and omit task. " +
                "The user reviews generated actions in the editor before saving or running them." +
                "\n\nACTION CATALOGUE:\n" + catalog.toString() +
                "\n\nCURRENT TASK:\n" + safeTask.toString();
        if (system.length() > 100000) throw new IllegalArgumentException("The current task is too large to send to AI.");

        JSONArray messages = new JSONArray()
                .put(new JSONObject().put("role", "system").put("content", system))
                .put(new JSONObject().put("role", "user").put("content", prompt.trim()));
        JSONObject request = new JSONObject()
                .put("model", model)
                .put("messages", messages)
                .put("temperature", 0.2)
                .put("stream", false);
        byte[] body = request.toString().getBytes(StandardCharsets.UTF_8);
        if (body.length > MAX_REQUEST_BYTES) throw new IllegalArgumentException("The AI request exceeded the size limit.");

        HttpsURLConnection connection = null;
        try {
            connection = (HttpsURLConnection) new URL(endpoint).openConnection();
            connection.setRequestMethod("POST");
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(45000);
            connection.setInstanceFollowRedirects(false);
            connection.setDoOutput(true);
            connection.setRequestProperty("Content-Type", "application/json; charset=utf-8");
            connection.setRequestProperty("Accept", "application/json");
            if (!token.isEmpty()) connection.setRequestProperty("Authorization", "Bearer " + token);
            connection.setFixedLengthStreamingMode(body.length);
            try (OutputStream output = connection.getOutputStream()) {
                output.write(body);
                output.flush();
            }

            int status = connection.getResponseCode();
            InputStream stream = status >= 200 && status < 300 ? connection.getInputStream() : connection.getErrorStream();
            if (stream == null) throw new IllegalStateException("AI endpoint returned HTTP " + status + ".");
            byte[] responseBytes = readLimited(stream, MAX_RESPONSE_BYTES);
            String responseText = new String(responseBytes, StandardCharsets.UTF_8);
            java.util.Arrays.fill(responseBytes, (byte) 0);
            if (status < 200 || status >= 300) {
                throw new IllegalStateException("AI endpoint returned HTTP " + status + ": " +
                        responseText.substring(0, Math.min(220, responseText.length())));
            }
            JSONObject envelope = new JSONObject(responseText);
            JSONArray choices = envelope.optJSONArray("choices");
            if (choices == null || choices.length() == 0) throw new IllegalStateException("AI response did not contain a completion.");
            JSONObject message = choices.getJSONObject(0).optJSONObject("message");
            if (message == null) throw new IllegalStateException("AI response did not contain a message.");
            String completion = message.optString("content", "").trim();
            JSONObject plan = parsePlan(completion);
            if (!plan.has("reply")) throw new IllegalStateException("AI plan is missing its reply.");
            return plan;
        } finally {
            java.util.Arrays.fill(body, (byte) 0);
            if (connection != null) connection.disconnect();
        }
    }

    private static JSONObject parsePlan(String raw) throws JSONException {
        String value = raw == null ? "" : raw.trim();
        String fence = String.valueOf((char) 96).repeat(3);
        if (value.startsWith(fence)) {
            int newline = value.indexOf('\n');
            int close = value.lastIndexOf(fence);
            if (newline >= 0 && close > newline) value = value.substring(newline + 1, close).trim();
        }
        int first = value.indexOf('{');
        int last = value.lastIndexOf('}');
        if (first < 0 || last <= first) throw new JSONException("AI response was not a JSON task plan.");
        return new JSONObject(value.substring(first, last + 1));
    }

    private static byte[] readLimited(InputStream stream, int maxBytes) throws Exception {
        try (InputStream input = stream; ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[8192];
            int total = 0;
            int count;
            while ((count = input.read(buffer)) != -1) {
                total += count;
                if (total > maxBytes) throw new IllegalStateException("AI response exceeded the size limit.");
                output.write(buffer, 0, count);
            }
            return output.toByteArray();
        }
    }
}
