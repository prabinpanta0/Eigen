package matcalc;

import java.io.IOException;
import java.io.PrintStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.List;

/**
 * Dependency-free runner for the shared vectors in tests/vectors.txt,
 * so the Java suite can run under a plain javac/java invocation (e.g.
 * in the Nix check sandbox, where fetching JUnit is not possible).
 * The JUnit test delegates to {@link #run(Path, PrintStream)}.
 * Format documented at the top of tests/vectors.txt.
 */
public final class VectorsCheck {

    private VectorsCheck() {}

    public static void main(String[] args) throws IOException {
        if (args.length != 1) {
            System.err.println("usage: VectorsCheck <vectors.txt>");
            System.exit(2);
        }
        int failed = run(Path.of(args[0]), System.out);
        System.out.println(failed == 0 ? "all cases passed" : failed + " case(s) failed");
        if (failed != 0) System.exit(1);
    }

    public static int run(Path vectors_path, PrintStream out) throws IOException {
        Deque<String> tokens = new ArrayDeque<>();
        for (String line : Files.readAllLines(vectors_path)) {
            if (line.startsWith("#")) continue;
            for (String tok : line.trim().split("\\s+")) {
                if (!tok.isEmpty()) tokens.add(tok);
            }
        }
        int passed = 0;
        int failed = 0;
        List<String> failures = new ArrayList<>();
        while (!tokens.isEmpty()) {
            String kw = tokens.poll();
            if (!kw.equals("case")) throw new IllegalArgumentException("expected 'case', got " + kw);
            String name = tokens.poll();
            String op = tokens.poll();
            String status = tokens.poll();
            double tol = 1e-9;
            double scalar = 0.0;
            while (!tokens.isEmpty() && tokens.peek().contains("=")) {
                String kv = tokens.poll();
                if (kv.startsWith("tol=")) tol = Double.parseDouble(kv.substring(4));
                else if (kv.startsWith("scalar=")) scalar = Double.parseDouble(kv.substring(7));
                else throw new IllegalArgumentException(name + ": unknown option " + kv);
            }
            expect_token(tokens, "a", name);
            Matrix a = next_matrix(tokens);
            Matrix b = null;
            if (op.equals("add") || op.equals("sub") || op.equals("mul")) {
                expect_token(tokens, "b", name);
                b = next_matrix(tokens);
            }
            Matrix expect = null;
            if (status.equals("ok")) {
                expect_token(tokens, "expect", name);
                expect = next_matrix(tokens);
            }
            expect_token(tokens, "end", name);

            Matrix result = null;
            double det_value = 0.0;
            boolean is_error = false;
            try {
                switch (op) {
                    case "add" -> result = Native.add(a, b);
                    case "sub" -> result = Native.sub(a, b);
                    case "mul" -> result = Native.mul(a, b);
                    case "scale" -> result = Native.scale(a, scalar);
                    case "transpose" -> result = Native.transpose(a);
                    case "inverse" -> result = Native.inverse(a);
                    case "det" -> det_value = Native.det(a);
                    default -> throw new IllegalArgumentException("unknown op " + op);
                }
            } catch (Native.EigenException e) {
                is_error = true;
            }
            boolean ok;
            if (status.equals("error")) {
                ok = is_error;
            } else if (is_error) {
                ok = false;
            } else if (op.equals("det")) {
                ok = Math.abs(det_value - expect.data()[0]) <= tol;
            } else {
                ok = result != null && result.close_to(expect, tol);
            }
            if (ok) {
                passed++;
                out.println("ok " + name);
            } else {
                failed++;
                failures.add(name);
                out.println("FAIL " + name);
            }
        }
        out.println(passed + " passed, " + failed + " failed");
        return failed;
    }

    private static void expect_token(Deque<String> tokens, String want, String case_name) {
        String got = tokens.poll();
        if (!want.equals(got)) {
            throw new IllegalArgumentException(case_name + ": expected '" + want + "', got '" + got + "'");
        }
    }

    private static Matrix next_matrix(Deque<String> tokens) {
        int rows = Integer.parseInt(tokens.poll());
        int cols = Integer.parseInt(tokens.poll());
        long count = Math.multiplyExact((long) rows, (long) cols);
        if (count > Integer.MAX_VALUE) {
            throw new IllegalArgumentException("matrix dimensions overflow: " + rows + "x" + cols);
        }
        double[] data = new double[(int) count];
        for (int i = 0; i < data.length; i++) {
            data[i] = Double.parseDouble(tokens.poll());
        }
        return new Matrix(rows, cols, data);
    }
}
