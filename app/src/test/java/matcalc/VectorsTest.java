package matcalc;

import org.junit.jupiter.api.Test;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class VectorsTest {

    private static Path vectors_path() {
        // Surefire runs with the app/ directory as working directory.
        Path candidate = Path.of("..", "tests", "vectors.txt");
        if (java.nio.file.Files.exists(candidate)) return candidate;
        return Path.of("tests", "vectors.txt");
    }

    @Test
    void shared_vectors_pass_through_ffm_engine() throws Exception {
        ByteArrayOutputStream buffer = new ByteArrayOutputStream();
        int failed;
        try (PrintStream ps = new PrintStream(buffer, true, StandardCharsets.UTF_8)) {
            failed = VectorsCheck.run(vectors_path(), ps);
        }
        assertEquals(0, failed, buffer.toString());
    }

    @Test
    void literal_round_trip() {
        Matrix m = Matrix.parse_literal("1,2;3,4");
        assertEquals(2, m.rows());
        assertEquals(2, m.cols());
        assertEquals("1,2;3,4", m.format());
        assertTrue(Matrix.parse_literal(m.format()).close_to(m, 0.0));
    }

    @Test
    void ragged_literal_is_rejected() {
        Optional<RuntimeException> thrown = Optional.empty();
        try {
            Matrix.parse_literal("1,2;3");
        } catch (RuntimeException e) {
            thrown = Optional.of(e);
        }
        assertTrue(thrown.isPresent());
    }
}
