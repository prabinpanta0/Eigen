<?php
// Pure-PHP (stdlib only) dense matrix library.
// Matrices are arrays of row arrays of floats: [[1.0, 2.0], [3.0, 4.0]].

class Eigen
{
    const PIVOT_REL_TOL = 1e-12;
    const NUMBER_RE = '/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/';

    private static function fail(string $msg): void
    {
        throw new InvalidArgumentException($msg);
    }

    private static function finiteNumber($v): bool
    {
        return (is_int($v) || is_float($v)) && is_finite((float)$v);
    }

    /** Validate $m; return [float copy, rows, cols]. */
    private static function validate($m): array
    {
        if (!is_array($m) || $m === [] || !array_is_list($m)) {
            self::fail("matrix must be a non-empty array of rows");
        }
        $cols = null;
        $copy = [];
        foreach ($m as $row) {
            if (!is_array($row) || $row === [] || !array_is_list($row)) {
                self::fail("matrix rows must be non-empty arrays of numbers");
            }
            if ($cols === null) {
                $cols = count($row);
            } elseif (count($row) !== $cols) {
                self::fail("ragged matrix: rows have different lengths");
            }
            $outRow = [];
            foreach ($row as $v) {
                if (!self::finiteNumber($v)) {
                    self::fail("matrix entry must be a finite number");
                }
                $outRow[] = (float)$v;
            }
            $copy[] = $outRow;
        }
        return [$copy, count($m), $cols];
    }

    private static function shape(int $r, int $c): string
    {
        return $r . "x" . $c;
    }

    public static function add($a, $b): array
    {
        [$a, $ar, $ac] = self::validate($a);
        [$b, $br, $bc] = self::validate($b);
        if ($ar !== $br || $ac !== $bc) {
            self::fail("dimension mismatch in add: " . self::shape($ar, $ac) . " vs " . self::shape($br, $bc));
        }
        $out = [];
        for ($i = 0; $i < $ar; $i++) {
            $row = [];
            for ($j = 0; $j < $ac; $j++) {
                $row[] = (float)($a[$i][$j] + $b[$i][$j]);
            }
            $out[] = $row;
        }
        return self::validate($out)[0];
    }

    public static function sub($a, $b): array
    {
        [$a, $ar, $ac] = self::validate($a);
        [$b, $br, $bc] = self::validate($b);
        if ($ar !== $br || $ac !== $bc) {
            self::fail("dimension mismatch in sub: " . self::shape($ar, $ac) . " vs " . self::shape($br, $bc));
        }
        $out = [];
        for ($i = 0; $i < $ar; $i++) {
            $row = [];
            for ($j = 0; $j < $ac; $j++) {
                $row[] = (float)($a[$i][$j] - $b[$i][$j]);
            }
            $out[] = $row;
        }
        return self::validate($out)[0];
    }

    public static function mul($a, $b): array
    {
        [$a, $ar, $ac] = self::validate($a);
        [$b, $br, $bc] = self::validate($b);
        if ($ac !== $br) {
            self::fail("dimension mismatch in mul: " . self::shape($ar, $ac) . " vs " . self::shape($br, $bc));
        }
        $out = [];
        for ($i = 0; $i < $ar; $i++) {
            $out[] = array_fill(0, $bc, 0.0);
        }
        for ($i = 0; $i < $ar; $i++) {
            for ($k = 0; $k < $ac; $k++) {
                $aik = (float)$a[$i][$k];
                if ($aik !== 0.0) {
                    for ($j = 0; $j < $bc; $j++) {
                        $out[$i][$j] = (float)($out[$i][$j] + $aik * $b[$k][$j]);
                    }
                }
            }
        }
        return self::validate($out)[0];
    }

    public static function scale($a, $s): array
    {
        [$a, $ar, $ac] = self::validate($a);
        if (!self::finiteNumber($s)) {
            self::fail("scalar must be a finite number");
        }
        $s = (float)$s;
        $out = [];
        for ($i = 0; $i < $ar; $i++) {
            $row = [];
            for ($j = 0; $j < $ac; $j++) {
                $row[] = (float)($a[$i][$j] * $s);
            }
            $out[] = $row;
        }
        return self::validate($out)[0];
    }

    public static function transpose($a): array
    {
        [$a, $ar, $ac] = self::validate($a);
        $out = [];
        for ($j = 0; $j < $ac; $j++) {
            $row = [];
            for ($i = 0; $i < $ar; $i++) {
                $row[] = (float)$a[$i][$j];
            }
            $out[] = $row;
        }
        return self::validate($out)[0];
    }

    private static function requireSquare($a, string $op): array
    {
        [$copy, $rows, $cols] = self::validate($a);
        if ($rows !== $cols) {
            self::fail($op . " requires a square matrix, got " . self::shape($rows, $cols));
        }
        return [$copy, $rows];
    }

    // eps = 1e-12 * max|entry| of input (0 if all zero; zero pivot <= eps is singular).
    private static function pivotEps(array $a, int $n): float
    {
        $scale = 0.0;
        for ($i = 0; $i < $n; $i++) {
            for ($j = 0; $j < $n; $j++) {
                $v = abs((float)$a[$i][$j]);
                if ($v > $scale) $scale = $v;
            }
        }
        return (float)(self::PIVOT_REL_TOL * $scale);
    }

    public static function det($a): float
    {
        [$m, $n] = self::requireSquare($a, "det");
        $eps = self::pivotEps($m, $n);
        $result = 1.0;
        for ($col = 0; $col < $n; $col++) {
            $pivot = $col;
            $best = abs((float)$m[$col][$col]);
            for ($r = $col + 1; $r < $n; $r++) {
                $v = abs((float)$m[$r][$col]);
                if ($v > $best) { $best = $v; $pivot = $r; }
            }
            if ($best <= $eps) {
                return 0.0;
            }
            if ($pivot !== $col) {
                $tmp = $m[$col]; $m[$col] = $m[$pivot]; $m[$pivot] = $tmp;
                $result = -$result;
            }
            $piv = (float)$m[$col][$col];
            $result = (float)($result * $piv);
            for ($r = $col + 1; $r < $n; $r++) {
                $factor = (float)($m[$r][$col] / $piv);
                if ($factor !== 0.0) {
                    for ($j = $col; $j < $n; $j++) {
                        $m[$r][$j] = (float)($m[$r][$j] - $factor * $m[$col][$j]);
                    }
                }
            }
        }
        if (!is_finite($result)) {
            self::fail("det result must be a finite number");
        }
        return (float)$result;
    }

    public static function determinant($a): float
    {
        return self::det($a);
    }

    public static function inverse($a): array
    {
        [$m, $n] = self::requireSquare($a, "inverse");
        $eps = self::pivotEps($m, $n);
        $aug = [];
        for ($i = 0; $i < $n; $i++) {
            $row = [];
            for ($j = 0; $j < $n; $j++) $row[] = (float)$m[$i][$j];
            for ($j = 0; $j < $n; $j++) $row[] = ($i === $j) ? 1.0 : 0.0;
            $aug[] = $row;
        }
        for ($col = 0; $col < $n; $col++) {
            $pivot = $col;
            $best = abs((float)$aug[$col][$col]);
            for ($r = $col + 1; $r < $n; $r++) {
                $v = abs((float)$aug[$r][$col]);
                if ($v > $best) { $best = $v; $pivot = $r; }
            }
            if ($best <= $eps) {
                self::fail("singular matrix: no inverse exists");
            }
            if ($pivot !== $col) {
                $tmp = $aug[$col]; $aug[$col] = $aug[$pivot]; $aug[$pivot] = $tmp;
            }
            $piv = (float)$aug[$col][$col];
            for ($j = 0; $j < 2 * $n; $j++) {
                $aug[$col][$j] = (float)($aug[$col][$j] / $piv);
            }
            for ($r = 0; $r < $n; $r++) {
                if ($r === $col) continue;
                $factor = (float)$aug[$r][$col];
                if ($factor !== 0.0) {
                    for ($j = 0; $j < 2 * $n; $j++) {
                        $aug[$r][$j] = (float)($aug[$r][$j] - $factor * $aug[$col][$j]);
                    }
                }
            }
        }
        $out = [];
        for ($i = 0; $i < $n; $i++) {
            $row = [];
            for ($j = 0; $j < $n; $j++) $row[] = (float)$aug[$i][$n + $j];
            $out[] = $row;
        }
        return self::validate($out)[0];
    }

    public static function inv($a): array
    {
        return self::inverse($a);
    }

    public static function formatNumber($value): string
    {
        if (!self::finiteNumber($value)) {
            self::fail("value to format must be a finite number");
        }
        $f = (float)$value;
        if ($f === 0.0) {
            return "0";
        }
        if ($f === floor($f) && abs($f) < 1e15) {
            return sprintf("%.0f", $f);
        }
        return sprintf("%.12g", $f);
    }

    public static function format($m): string
    {
        [$copy] = self::validate($m);
        $rowStrs = [];
        foreach ($copy as $row) {
            $entries = [];
            foreach ($row as $v) $entries[] = self::formatNumber($v);
            $rowStrs[] = implode(",", $entries);
        }
        return implode(";", $rowStrs);
    }

    public static function parseNumberToken(string $token): float
    {
        $t = trim($token);
        if ($t === "") {
            self::fail("empty entry in matrix literal");
        }
        if (!preg_match(self::NUMBER_RE, $t)) {
            self::fail("bad number '" . $t . "' in matrix literal");
        }
        $v = (float)$t;
        if (!is_finite($v)) {
            self::fail("bad number '" . $t . "' in matrix literal");
        }
        return $v;
    }

    // Accepts "1,2;3,4", "[1,2;3,4]" and "[[1,2],[3,4]]".
    public static function parseLiteral($s): array
    {
        if (!is_string($s)) {
            self::fail("matrix literal must be a string");
        }
        $text = trim($s);
        if ($text === "") {
            self::fail("empty matrix literal");
        }
        if (str_starts_with($text, "[")) {
            if (!str_ends_with($text, "]")) {
                self::fail("malformed bracketed matrix literal");
            }
            $inner = trim(substr($text, 1, -1));
            if (str_starts_with($inner, "[")) {
                $transformed = preg_replace('/\]\s*,\s*\[/', ";", $inner);
                if ($transformed === null || substr_count($transformed, "[") !== 1 || substr_count($transformed, "]") !== 1 ||
                    !str_starts_with($transformed, "[") || !str_ends_with($transformed, "]")) {
                    self::fail("malformed bracketed matrix literal");
                }
                $inner2 = substr($transformed, 1, -1);
                if (str_contains($inner2, "[") || str_contains($inner2, "]")) {
                    self::fail("malformed bracketed matrix literal");
                }
                $rowTexts = explode(";", $inner2);
            } else {
                if (str_contains($inner, "[") || str_contains($inner, "]")) {
                    self::fail("malformed bracketed matrix literal");
                }
                $rowTexts = explode(";", $inner);
            }
        } elseif (str_contains($text, "[") || str_contains($text, "]")) {
            self::fail("malformed matrix literal");
        } else {
            $rowTexts = explode(";", $text);
        }
        $rows = [];
        foreach ($rowTexts as $rowText) {
            if (trim($rowText) === "") {
                self::fail("empty row in matrix literal");
            }
            $row = [];
            foreach (explode(",", $rowText) as $tok) {
                $row[] = self::parseNumberToken($tok);
            }
            $rows[] = $row;
        }
        return self::validate($rows)[0];
    }
}

// Plain-function aliases for convenience.
function eigen_add($a, $b) { return Eigen::add($a, $b); }
function eigen_sub($a, $b) { return Eigen::sub($a, $b); }
function eigen_mul($a, $b) { return Eigen::mul($a, $b); }
function eigen_scale($a, $s) { return Eigen::scale($a, $s); }
function eigen_transpose($a) { return Eigen::transpose($a); }
function eigen_det($a) { return Eigen::det($a); }
function eigen_inverse($a) { return Eigen::inverse($a); }
function eigen_parse_literal($s) { return Eigen::parseLiteral($s); }
function eigen_format($m) { return Eigen::format($m); }
function eigen_format_number($v) { return Eigen::formatNumber($v); }
