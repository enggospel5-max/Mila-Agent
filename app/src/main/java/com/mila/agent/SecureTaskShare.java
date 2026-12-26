package com.mila.agent;

import android.util.Base64;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import javax.crypto.Cipher;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.PBEKeySpec;
import javax.crypto.spec.SecretKeySpec;

/** Password-protected portable task sharing. The password is never stored. */
final class SecureTaskShare {
    private static final String PREFIX = "MILAENC1:";
    private static final int ITERATIONS = 150000;
    private SecureTaskShare() { }

    static String encrypt(String json, char[] password) throws Exception {
        if (password == null || password.length < 8) throw new IllegalArgumentException("Use at least 8 characters");
        byte[] salt = new byte[16], iv = new byte[12];
        SecureRandom random = new SecureRandom(); random.nextBytes(salt); random.nextBytes(iv);
        byte[] key = derive(password, salt);
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "AES"), new GCMParameterSpec(128, iv));
        cipher.updateAAD(PREFIX.getBytes(StandardCharsets.UTF_8));
        byte[] ciphertext = cipher.doFinal(json.getBytes(StandardCharsets.UTF_8));
        ByteBuffer payload = ByteBuffer.allocate(4 + salt.length + iv.length + ciphertext.length);
        payload.putInt(ITERATIONS).put(salt).put(iv).put(ciphertext);
        java.util.Arrays.fill(key, (byte) 0);
        return PREFIX + Base64.encodeToString(payload.array(), Base64.NO_WRAP);
    }

    static String decrypt(String encoded, char[] password) throws Exception {
        if (encoded == null || !encoded.startsWith(PREFIX)) throw new IllegalArgumentException("Not an encrypted Mila task");
        byte[] payload = Base64.decode(encoded.substring(PREFIX.length()), Base64.NO_WRAP);
        ByteBuffer buffer = ByteBuffer.wrap(payload);
        int iterations = buffer.getInt();
        if (iterations < 100000 || iterations > 300000) throw new IllegalArgumentException("Unsupported share format");
        byte[] salt = new byte[16], iv = new byte[12]; buffer.get(salt); buffer.get(iv);
        byte[] ciphertext = new byte[buffer.remaining()]; buffer.get(ciphertext);
        byte[] key = derive(password, salt);
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key, "AES"), new GCMParameterSpec(128, iv));
        cipher.updateAAD(PREFIX.getBytes(StandardCharsets.UTF_8));
        byte[] clear = cipher.doFinal(ciphertext);
        java.util.Arrays.fill(key, (byte) 0);
        return new String(clear, StandardCharsets.UTF_8);
    }

    private static byte[] derive(char[] password, byte[] salt) throws Exception {
        PBEKeySpec spec = new PBEKeySpec(password, salt, ITERATIONS, 256);
        try { return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).getEncoded(); }
        finally { spec.clearPassword(); }
    }

    static boolean isEncrypted(String text) { return text != null && text.startsWith(PREFIX); }
}
