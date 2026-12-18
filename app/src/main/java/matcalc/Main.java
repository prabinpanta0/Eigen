package matcalc;

/**
 * Eigen CLI: {@code eigen <op> <a> [b]} where matrices use the literal
 * format {@code "1,2;3,4"} (rows by ';', entries by ',').
 * Scale is {@code eigen scale <scalar> <a>}. All math runs in the C++
 * engine through FFM (see {@link Native}).
 */
public final class Main {

    private Main() {}

    public static void main(String[] args) {
        int code = run(args);
        if (code != 0) System.exit(code);
    }

    static int run(String[] args) {
        if (args.length == 0) {
            usage();
            return 2;
        }
        String op = args[0];
        try {
            switch (op) {
                case "add", "sub", "mul" -> {
                    if (args.length != 3) { usage(); return 2; }
                    Matrix a = Matrix.parse_literal(args[1]);
                    Matrix b = Matrix.parse_literal(args[2]);
                    Matrix r = switch (op) {
                        case "add" -> Native.add(a, b);
                        case "sub" -> Native.sub(a, b);
                        default -> Native.mul(a, b);
                    };
                    System.out.println(r.format());
                }
                case "scale" -> {
                    if (args.length != 3) { usage(); return 2; }
                    double scalar = Double.parseDouble(args[1]);
                    System.out.println(Native.scale(Matrix.parse_literal(args[2]), scalar).format());
                }
                case "transpose", "inverse" -> {
                    if (args.length != 2) { usage(); return 2; }
                    Matrix a = Matrix.parse_literal(args[1]);
                    Matrix r = op.equals("transpose") ? Native.transpose(a) : Native.inverse(a);
                    System.out.println(r.format());
                }
                case "det" -> {
                    if (args.length != 2) { usage(); return 2; }
                    double d = Native.det(Matrix.parse_literal(args[1]));
                    System.out.println(Matrix.format_number(d));
                }
                default -> {
                    System.err.println("error: unknown op '" + sanitize(op) + "'");
                    usage();
                    return 2;
                }
            }
            return 0;
        } catch (NumberFormatException e) {
            System.err.println("error: bad scalar '" + sanitize(args[1]) + "'");
            return 2;
        } catch (RuntimeException e) {
            System.err.println("error: " + sanitize(e.getMessage()));
            return 1;
        }
    }

    /** Replaces ISO control characters (e.g. terminal escapes) with '?'. */
    static String sanitize(String s) {
        if (s == null) return "null";
        StringBuilder sb = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            sb.append(Character.isISOControl(c) ? '?' : c);
        }
        return sb.toString();
    }

    private static void usage() {
        System.err.println("usage: eigen <add|sub|mul|transpose|det|inverse> <a> [b]");
        System.err.println("       eigen scale <scalar> <a>");
        System.err.println("matrices look like \"1,2;3,4\"");
    }
}
