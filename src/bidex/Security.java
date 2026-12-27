package bidex;

import java.nio.charset.StandardCharsets;
import java.security.*;                            // MessageDigest, SecureRandom
import java.util.Base64;
import javax.crypto.Mac;                           // HMAC signatures
import javax.crypto.SecretKeyFactory;              // PBKDF2
import javax.crypto.spec.PBEKeySpec;
import javax.crypto.spec.SecretKeySpec;

/** Password hashing and signed login tokens, using only the JDK. */
final class Security {
    private static byte[] key;                     // token signing key

    static void configure(String secret) {
        if (secret == null || secret.length() < 32) throw new IllegalStateException("secret must be 32+ characters");
        key = secret.getBytes(StandardCharsets.UTF_8);
    }

    static String newSalt() {                      // 16 random bytes as 32 hex characters
        byte[] b = new byte[16];
        new SecureRandom().nextBytes(b);
        return hex(b);
    }

    static String hash(String password, String salt) {   // deliberately slow, to resist guessing
        try {
            PBEKeySpec spec = new PBEKeySpec(password.toCharArray(),
                    salt.getBytes(StandardCharsets.UTF_8), 240_000, 256);
            return hex(SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).getEncoded());
        } catch (GeneralSecurityException e) { throw new IllegalStateException(e); }
    }

    static boolean same(String a, String b) {      // constant-time comparison
        return MessageDigest.isEqual(a.getBytes(StandardCharsets.UTF_8), b.getBytes(StandardCharsets.UTF_8));
    }

    static String token(long userId) {             // "userId.expiry.signature"
        String body = userId + "." + (System.currentTimeMillis() / 1000 + 8 * 3600);   // 8 hours
        return body + "." + sign(body);
    }

    static long userId(String token) {             // verify signature and expiry
        String[] p = token.split("\\.");
        if (p.length == 3 && same(sign(p[0] + "." + p[1]), p[2])
                && Long.parseLong(p[1]) > System.currentTimeMillis() / 1000) return Long.parseLong(p[0]);
        throw new ApiError(401, "Invalid or expired token");
    }

    private static String sign(String body) {      // HMAC-SHA256 of the body
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(key, "HmacSHA256"));
            return Base64.getUrlEncoder().withoutPadding()
                    .encodeToString(mac.doFinal(body.getBytes(StandardCharsets.UTF_8)));
        } catch (GeneralSecurityException e) { throw new IllegalStateException(e); }
    }

    private static String hex(byte[] bytes) {      // bytes to hex text
        StringBuilder b = new StringBuilder();
        for (byte x : bytes) b.append(String.format("%02x", x));
        return b.toString();
    }
}
