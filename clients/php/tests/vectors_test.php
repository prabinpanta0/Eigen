<?php
// Runs the shared Eigen test vectors with plain PHP (no test framework).
// Usage: php tests/vectors_test.php [path-to-vectors.txt]
// Default path is <repo>/tests/vectors.txt, resolved relative to this
// script (../../tests/vectors.txt relative to the clients/php directory).

require_once __DIR__ . "/../eigen.php";

$path = $argv[1] ?? (__DIR__ . "/../../../tests/vectors.txt");
$content = @file_get_contents($path);
if ($content === false) {
    fwrite(STDERR, "error: cannot open vectors file '" . $path . "'\n");
    exit(1);
}

// Tokenize: skip comment lines (first non-space char '#'), split on whitespace.
$tokens = [];
foreach (explode("\n", $content) as $line) {
    $stripped = rtrim($line, "\r");
    if (preg_match('/^\s*#/', $stripped)) continue;
    foreach (preg_split('/\s+/', trim($stripped)) ?: [] as $tok) {
        if ($tok !== "") $tokens[] = $tok;
    }
}

$pos = 0;
function peek_tok(): ?string
{
    global $tokens, $pos;
    return $tokens[$pos] ?? null;
}
function next_tok(): ?string
{
    global $tokens, $pos;
    $t = $tokens[$pos] ?? null;
    $pos++;
    return $t;
}
function parse_num(?string $tok): float
{
    if ($tok === null || !preg_match(Eigen::NUMBER_RE, $tok)) {
        throw new RuntimeException("malformed number in vectors file");
    }
    return (float)$tok;
}
function read_matrix(): array
{
    $rows = (int)parse_num(next_tok());
    $cols = (int)parse_num(next_tok());
    if ($rows <= 0 || $cols <= 0) throw new RuntimeException("malformed matrix dimensions in vectors file");
    $m = [];
    for ($i = 0; $i < $rows; $i++) {
        $row = [];
        for ($j = 0; $j < $cols; $j++) $row[] = parse_num(next_tok());
        $m[] = $row;
    }
    return $m;
}
function matrices_close($got, $expected, float $tol): bool
{
    if (!is_array($got) || count($got) !== count($expected)) return false;
    foreach ($expected as $i => $expRow) {
        if (!is_array($got[$i]) || count($got[$i]) !== count($expRow)) return false;
        foreach ($expRow as $j => $ev) {
            $v = $got[$i][$j];
            if (!is_int($v) && !is_float($v)) return false;
            $fv = (float)$v;
            if (!is_finite($fv)) return false; // NaN/Inf must fail
            if (abs($fv - (float)$ev) > $tol) return false;
        }
    }
    return true;
}

$passed = 0; $failed = 0;
while (peek_tok() !== null) {
    $kw = next_tok();
    if ($kw !== "case") {
        fwrite(STDERR, "error: expected 'case', got '" . $kw . "'\n");
        exit(1);
    }
    $name = next_tok(); $op = next_tok(); $status = next_tok();
    $tol = 1e-9; $scalar = null;
    while (peek_tok() !== null && preg_match('/^\w+=/', peek_tok())) {
        $kv = next_tok();
        [$k, $v] = explode("=", $kv, 2);
        if ($k === "tol") $tol = (float)$v;
        elseif ($k === "scalar") $scalar = (float)$v;
    }
    if (next_tok() !== "a") throw new RuntimeException("expected 'a' in case " . $name);
    $a = read_matrix();
    $b = null;
    if (peek_tok() === "b") { next_tok(); $b = read_matrix(); }
    $expected = null;
    if (peek_tok() === "expect") { next_tok(); $expected = read_matrix(); }
    if (peek_tok() === "end") next_tok();

    $compute = function () use ($op, $a, $b, $scalar) {
        switch ($op) {
            case "add": return Eigen::add($a, $b);
            case "sub": return Eigen::sub($a, $b);
            case "mul": return Eigen::mul($a, $b);
            case "scale": return Eigen::scale($a, $scalar);
            case "transpose": return Eigen::transpose($a);
            case "det": return [[Eigen::det($a)]];
            case "inverse": return Eigen::inverse($a);
            default: throw new InvalidArgumentException("unknown op '" . $op . "'");
        }
    };

    $okCall = true; $result = null;
    try {
        $result = $compute();
    } catch (Throwable $e) {
        $okCall = false;
    }
    if ($status === "error") $caseOk = !$okCall;
    elseif ($status === "ok") $caseOk = $okCall && matrices_close($result, $expected, $tol);
    else $caseOk = false;

    if ($caseOk) { echo "ok " . $name . "\n"; $passed++; }
    else { echo "FAIL " . $name . "\n"; $failed++; }
}
echo $passed . " passed, " . $failed . " failed, " . ($passed + $failed) . " total\n";
exit($failed > 0 ? 1 : 0);
