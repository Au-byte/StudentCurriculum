import studentCurriculum.Passwords;

/** Installer helper. Only hashes enter the MySQL client via its input pipe. */
public final class DemoHashes {
    private DemoHashes() {}
    public static void main(String[] args) {
        String first = System.getenv("SCS_DEMO_PASSWORD");
        int count = args.length == 1 ? Integer.parseInt(args[0]) : 0;
        if (count < 1 || count > 1000 || first == null || first.trim().length() < 10 || first.length() > 128) {
            throw new IllegalArgumentException("Missing demo credentials or invalid sample size.");
        }
        for (int i = 0; i < count; i++) {
            System.out.println(Passwords.hash(first));
        }
    }
}
