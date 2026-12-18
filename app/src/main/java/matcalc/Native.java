package matcalc;

import java.lang.foreign.Arena;
import java.lang.foreign.FunctionDescriptor;
import java.lang.foreign.Linker;
import java.lang.foreign.MemorySegment;
import java.lang.foreign.SymbolLookup;
import java.lang.foreign.ValueLayout;
import java.lang.invoke.MethodHandle;
import java.nio.file.Path;
import java.util.Optional;

/**
 * FFM (Project Panama) bindings for the C++ engine in {@code engine/}.
 * No JNI, no subprocess: downcalls go through
 * {@link java.lang.invoke.MethodHandle}s created from
 * {@link FunctionDescriptor}s against libmatcalc.
 *
 * Library resolution order: system property {@code eigen.lib}, then
 * environment variable {@code EIGEN_LIB}, then the platform search path
 * for a library named {@code matcalc}.
 */
public final class Native {

    private Native() {}

    private static final Linker LINKER = Linker.nativeLinker();

    private static final MethodHandle ADD = downcall("eigen_add", binary_desc());
    private static final MethodHandle SUB = downcall("eigen_sub", binary_desc());
    private static final MethodHandle MUL = downcall("eigen_mul", binary_desc());
    private static final MethodHandle SCALE = downcall("eigen_scale",
            FunctionDescriptor.of(ValueLayout.JAVA_INT,
                    ValueLayout.JAVA_LONG, ValueLayout.JAVA_LONG,
                    ValueLayout.ADDRESS, ValueLayout.JAVA_DOUBLE,
                    ValueLayout.ADDRESS));
    private static final MethodHandle TRANSPOSE = downcall("eigen_transpose", unary_desc());
    private static final MethodHandle DET = downcall("eigen_det", unary_desc());
    private static final MethodHandle INVERSE = downcall("eigen_inverse", unary_desc());
    private static final MethodHandle STATUS_STR = downcall("eigen_status_str",
            FunctionDescriptor.of(ValueLayout.ADDRESS, ValueLayout.JAVA_INT));

    private static FunctionDescriptor binary_desc() {
        return FunctionDescriptor.of(ValueLayout.JAVA_INT,
                ValueLayout.JAVA_LONG, ValueLayout.JAVA_LONG, ValueLayout.ADDRESS,
                ValueLayout.JAVA_LONG, ValueLayout.JAVA_LONG, ValueLayout.ADDRESS,
                ValueLayout.ADDRESS);
    }

    private static FunctionDescriptor unary_desc() {
        return FunctionDescriptor.of(ValueLayout.JAVA_INT,
                ValueLayout.JAVA_LONG, ValueLayout.JAVA_LONG,
                ValueLayout.ADDRESS, ValueLayout.ADDRESS);
    }

    private static MethodHandle downcall(String name, FunctionDescriptor desc) {
        Optional<MemorySegment> address = lookup().find(name);
        if (address.isEmpty()) {
            throw new IllegalStateException("symbol '" + name + "' not found in native engine");
        }
        return LINKER.downcallHandle(address.get(), desc);
    }

    private static SymbolLookup lookup() {
        String configured = System.getProperty("eigen.lib");
        if (configured == null || configured.isBlank()) {
            configured = System.getenv("EIGEN_LIB");
        }
        if (configured != null && !configured.isBlank()) {
            Path path = Path.of(configured);
            // Accept either the library file itself or a directory
            // containing it (e.g. engine/build/lib from ./build.sh).
            if (java.nio.file.Files.isDirectory(path)) {
                for (String name : library_filenames()) {
                    Path candidate = path.resolve(name);
                    if (java.nio.file.Files.isRegularFile(candidate)) {
                        return SymbolLookup.libraryLookup(candidate, Arena.global());
                    }
                }
            }
            return SymbolLookup.libraryLookup(path, Arena.global());
        }
        // CMake/Nix emit libmatcalc; build.sh's direct-compile fallback
        // emits libeigen. Try both names on the platform search path.
        try {
            return SymbolLookup.libraryLookup("matcalc", Arena.global());
        } catch (IllegalArgumentException | UnsatisfiedLinkError e) {
            return SymbolLookup.libraryLookup("eigen", Arena.global());
        }
    }

    private static String[] library_filenames() {
        String os = System.getProperty("os.name", "").toLowerCase(java.util.Locale.ROOT);
        if (os.contains("win")) {
            return new String[] {"matcalc.dll", "eigen.dll"};
        } else if (os.contains("mac") || os.contains("darwin")) {
            return new String[] {"libmatcalc.dylib", "libeigen.dylib"};
        }
        return new String[] {"libmatcalc.so", "libeigen.so"};
    }

    /** Exception carrying an engine status code and its message. */
    public static final class EigenException extends RuntimeException {
        private final int status;

        EigenException(int status) {
            super(status_message(status));
            this.status = status;
        }

        public int status() { return status; }
    }

    private static String status_message(int status) {
        try {
            MemorySegment ptr = (MemorySegment) STATUS_STR.invokeExact(status);
            if (ptr == null || ptr.equals(MemorySegment.NULL)) return "engine error " + status;
            // Downcall ADDRESS results are zero-sized segments; reinterpret
            // with a bounded length before reading the C string.
            MemorySegment bounded = ptr.reinterpret(512);
            StringBuilder sb = new StringBuilder();
            for (long i = 0; i < bounded.byteSize(); i++) {
                byte b = bounded.get(ValueLayout.JAVA_BYTE, i);
                if (b == 0) break;
                sb.append((char) b);
            }
            return sb.toString();
        } catch (Error e) {
            throw e;
        } catch (Throwable e) {
            return "engine error " + status;
        }
    }

    private interface BinaryCall {
        int apply(long ar, long ac, MemorySegment a,
                  long br, long bc, MemorySegment b, MemorySegment out) throws Throwable;
    }

    private static Matrix binary(Matrix a, Matrix b, MethodHandle handle,
                                 int out_rows, int out_cols) {
        try (Arena arena = Arena.ofConfined()) {
            double[] ad = a.data();
            double[] bd = b.data();
            MemorySegment a_seg = segment(arena, ad);
            MemorySegment b_seg = segment(arena, bd);
            MemorySegment out_seg = arena.allocate(
                    (long) out_rows * out_cols * ValueLayout.JAVA_DOUBLE.byteSize());
            int status = (int) handle.invokeExact(
                    (long) a.rows(), (long) a.cols(), a_seg,
                    (long) b.rows(), (long) b.cols(), b_seg, out_seg);
            if (status != 0) throw new EigenException(status);
            return new Matrix(out_rows, out_cols, read(out_seg, out_rows * out_cols));
        } catch (EigenException e) {
            throw e;
        } catch (Error e) {
            // Fatal errors (OOM, ThreadDeath, ...) must propagate as-is.
            throw e;
        } catch (Throwable e) {
            throw new IllegalStateException("native call failed", e);
        }
    }

    private static MemorySegment segment(Arena arena, double[] values) {
        MemorySegment seg = arena.allocate(
                (long) values.length * ValueLayout.JAVA_DOUBLE.byteSize());
        for (int i = 0; i < values.length; i++) {
            seg.set(ValueLayout.JAVA_DOUBLE, (long) i * ValueLayout.JAVA_DOUBLE.byteSize(), values[i]);
        }
        return seg;
    }

    private static double[] read(MemorySegment seg, int count) {
        double[] out = new double[count];
        for (int i = 0; i < count; i++) {
            out[i] = seg.get(ValueLayout.JAVA_DOUBLE, (long) i * ValueLayout.JAVA_DOUBLE.byteSize());
        }
        return out;
    }

    public static Matrix add(Matrix a, Matrix b) {
        return binary(a, b, ADD, a.rows(), a.cols());
    }

    public static Matrix sub(Matrix a, Matrix b) {
        return binary(a, b, SUB, a.rows(), a.cols());
    }

    public static Matrix mul(Matrix a, Matrix b) {
        int out_cols = (a.cols() == b.rows()) ? b.cols() : 0;
        if (out_cols == 0) {
            // Let the engine produce the canonical error message.
            return binary(a, b, MUL, a.rows(), 1);
        }
        return binary(a, b, MUL, a.rows(), out_cols);
    }

    public static Matrix scale(Matrix a, double scalar) {
        try (Arena arena = Arena.ofConfined()) {
            MemorySegment a_seg = segment(arena, a.data());
            MemorySegment out_seg = arena.allocate(
                    (long) a.rows() * a.cols() * ValueLayout.JAVA_DOUBLE.byteSize());
            int status = (int) SCALE.invokeExact(
                    (long) a.rows(), (long) a.cols(), a_seg, scalar, out_seg);
            if (status != 0) throw new EigenException(status);
            return new Matrix(a.rows(), a.cols(), read(out_seg, a.rows() * a.cols()));
        } catch (EigenException e) {
            throw e;
        } catch (Error e) {
            // Fatal errors (OOM, ThreadDeath, ...) must propagate as-is.
            throw e;
        } catch (Throwable e) {
            throw new IllegalStateException("native call failed", e);
        }
    }

    private static Matrix unary(Matrix a, MethodHandle handle, int out_rows, int out_cols) {
        try (Arena arena = Arena.ofConfined()) {
            MemorySegment a_seg = segment(arena, a.data());
            MemorySegment out_seg = arena.allocate(
                    (long) Math.max(1, out_rows * out_cols) * ValueLayout.JAVA_DOUBLE.byteSize());
            int status = (int) handle.invokeExact(
                    (long) a.rows(), (long) a.cols(), a_seg, out_seg);
            if (status != 0) throw new EigenException(status);
            return new Matrix(out_rows, out_cols, read(out_seg, out_rows * out_cols));
        } catch (EigenException e) {
            throw e;
        } catch (Error e) {
            // Fatal errors (OOM, ThreadDeath, ...) must propagate as-is.
            throw e;
        } catch (Throwable e) {
            throw new IllegalStateException("native call failed", e);
        }
    }

    public static Matrix transpose(Matrix a) {
        return unary(a, TRANSPOSE, a.cols(), a.rows());
    }

    public static double det(Matrix a) {
        Matrix r = unary(a, DET, 1, 1);
        return r.data()[0];
    }

    public static Matrix inverse(Matrix a) {
        int n = (a.rows() == a.cols()) ? a.rows() : 1;
        return unary(a, INVERSE, n, n);
    }
}
