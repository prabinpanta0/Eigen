package matcalc;

import java.util.Arrays;
import java.util.Objects;

/** Dense row-major matrix. CLI literal format: rows separated by ';', entries by ','. */
public final class Matrix {

    private final int rows;
    private final int cols;
    private final double[] data;

    public Matrix(int rows, int cols, double[] data) {
        if (rows <= 0 || cols <= 0) {
            throw new IllegalArgumentException("matrix dimensions must be positive");
        }
        Objects.requireNonNull(data, "data");
        long count;
        try {
            count = Math.multiplyExact((long) rows, (long) cols);
        } catch (ArithmeticException e) {
            throw new IllegalArgumentException("matrix dimensions overflow: " + rows + "x" + cols);
        }
        if (count > Integer.MAX_VALUE || count != data.length) {
            throw new IllegalArgumentException(
                    "expected " + count + " values, got " + data.length);
        }
        this.rows = rows;
        this.cols = cols;
        this.data = Arrays.copyOf(data, data.length);
    }

    public static Matrix from_rows(double[][] rows_data) {
        if (rows_data.length == 0 || rows_data[0].length == 0) {
            throw new IllegalArgumentException("matrix must be non-empty");
        }
        int cols = rows_data[0].length;
        long count;
        try {
            count = Math.multiplyExact((long) rows_data.length, (long) cols);
        } catch (ArithmeticException e) {
            throw new IllegalArgumentException("matrix dimensions overflow");
        }
        if (count > Integer.MAX_VALUE) {
            throw new IllegalArgumentException("matrix dimensions overflow: " + count);
        }
        double[] flat = new double[(int) count];
        for (int i = 0; i < rows_data.length; i++) {
            if (rows_data[i].length != cols) {
                throw new IllegalArgumentException("ragged matrix literal");
            }
            System.arraycopy(rows_data[i], 0, flat, i * cols, cols);
        }
        return new Matrix(rows_data.length, cols, flat);
    }

    /** Parses e.g. "1,2;3,4". */
    public static Matrix parse_literal(String literal) {
        String trimmed = literal.trim();
        if (trimmed.isEmpty()) {
            throw new IllegalArgumentException("empty matrix literal");
        }
        String[] row_parts = trimmed.split(";", -1);
        double[][] rows_data = new double[row_parts.length][];
        for (int i = 0; i < row_parts.length; i++) {
            if (row_parts[i].trim().isEmpty()) {
                throw new IllegalArgumentException("empty row in literal");
            }
            String[] entries = row_parts[i].split(",", -1);
            rows_data[i] = new double[entries.length];
            for (int j = 0; j < entries.length; j++) {
                String entry = entries[j].trim();
                if (entry.isEmpty()) {
                    throw new IllegalArgumentException("empty entry in literal");
                }
                try {
                    rows_data[i][j] = Double.parseDouble(entry);
                } catch (NumberFormatException e) {
                    throw new IllegalArgumentException(
                            "bad number '" + Main.sanitize(entry) + "' in literal");
                }
            }
        }
        return from_rows(rows_data);
    }

    public int rows() { return rows; }
    public int cols() { return cols; }
    public double[] data() { return Arrays.copyOf(data, data.length); }

    /** Formats back to the CLI literal format, e.g. "1,2;3,4". */
    public String format() {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < rows; i++) {
            if (i > 0) sb.append(';');
            for (int j = 0; j < cols; j++) {
                if (j > 0) sb.append(',');
                sb.append(format_number(data[i * cols + j]));
            }
        }
        return sb.toString();
    }

    static String format_number(double v) {
        if (v == Math.rint(v) && Math.abs(v) < 1e15) {
            return Long.toString((long) v);
        }
        return Double.toString(v);
    }

    public boolean close_to(Matrix other, double tol) {
        if (rows != other.rows || cols != other.cols) return false;
        for (int i = 0; i < data.length; i++) {
            if (Double.isNaN(data[i]) || Double.isNaN(other.data[i])) return false;
            if (Math.abs(data[i] - other.data[i]) > tol) return false;
        }
        return true;
    }

    @Override
    public String toString() {
        return format();
    }
}
