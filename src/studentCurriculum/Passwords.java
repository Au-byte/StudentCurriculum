package studentCurriculum;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.Base64;
import org.bouncycastle.crypto.generators.Argon2BytesGenerator;
import org.bouncycastle.crypto.params.Argon2Parameters;

/** Argon2id v1.3. A distinct salt is generated for every stored password. */
public final class Passwords {
    private static final SecureRandom RANDOM = new SecureRandom();
    private static final String PREFIX = "$argon2id$v=19$m=19456,t=2,p=1$";
    private Passwords() {}
    private static byte[] random(int n) {
        byte[] b = new byte[n];
        RANDOM.nextBytes(b);
        return b;
    }
    public static String token() {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(random(32));
    }
    private static byte[] derive(String password, byte[] salt) {
        Argon2Parameters params = new Argon2Parameters.Builder(Argon2Parameters.ARGON2_id)
            .withVersion(Argon2Parameters.ARGON2_VERSION_13).withParallelism(1)
            .withMemoryAsKB(19456).withIterations(2).withSalt(salt).build();
        Argon2BytesGenerator generator = new Argon2BytesGenerator();
        generator.init(params);
        byte[] key = new byte[32];
        byte[] value = password.getBytes(StandardCharsets.UTF_8);
        try {
            generator.generateBytes(value, key);
            return key;
        } finally {
            Arrays.fill(value, (byte)0);
        }
    }
    public static String hash(String password) {
        byte[] salt = random(16);
        Base64.Encoder b64 = Base64.getEncoder().withoutPadding();
        return PREFIX + b64.encodeToString(salt) + "$" + b64.encodeToString(derive(password,salt));
    }
    public static boolean encoded(String hash) {
        return hash != null && hash.startsWith(PREFIX) && hash.length() == PREFIX.length() + 66;
    }
    public static boolean matches(String value, String hash) {
        if (value == null || value.length()>128 || !encoded(hash)) return false;
        try {
            String[] parts = hash.substring(PREFIX.length()).split("\\$");
            if (parts.length!=2) return false;
            byte[] expected = Base64.getDecoder().decode(parts[1]);
            return MessageDigest.isEqual(expected, derive(value,Base64.getDecoder().decode(parts[0])));
        } catch (IllegalArgumentException ex) { return false; }
    }
}
