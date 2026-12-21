<?php
// CLI: php main.php <op> <a> [b]  |  php main.php scale <scalar> <a>
// ops: add sub mul scale transpose det inverse; scale takes a scalar first.
// Matrices use the literal format "1,2;3,4" (rows ';', entries ',').

require_once __DIR__ . "/eigen.php";

function usage(): void
{
    fwrite(STDERR, "usage: php main.php <op> <a> [b]\n");
    fwrite(STDERR, "       php main.php scale <scalar> <a>\n");
    fwrite(STDERR, "ops: add sub mul scale transpose det inverse\n");
    exit(2);
}

$op = $argv[1] ?? null;
if ($op === null) usage();
$arity = ["add" => 3, "sub" => 3, "mul" => 3, "scale" => 3, "transpose" => 2, "det" => 2, "inverse" => 2];
if (!isset($arity[$op]) || $argc - 1 !== $arity[$op]) usage();

try {
    if ($op === "scale") {
        $tok = trim($argv[2]);
        if (!preg_match(Eigen::NUMBER_RE, $tok)) {
            throw new InvalidArgumentException("invalid scalar '" . $argv[2] . "'");
        }
        $scalar = (float)$tok;
        if (!is_finite($scalar)) {
            throw new InvalidArgumentException("invalid scalar '" . $argv[2] . "'");
        }
        $result = Eigen::format(Eigen::scale(Eigen::parseLiteral($argv[3]), $scalar));
    } elseif ($op === "det") {
        $result = Eigen::formatNumber(Eigen::det(Eigen::parseLiteral($argv[2])));
    } elseif ($op === "transpose") {
        $result = Eigen::format(Eigen::transpose(Eigen::parseLiteral($argv[2])));
    } elseif ($op === "inverse") {
        $result = Eigen::format(Eigen::inverse(Eigen::parseLiteral($argv[2])));
    } else {
        $a = Eigen::parseLiteral($argv[2]);
        $b = Eigen::parseLiteral($argv[3]);
        if ($op === "add") $result = Eigen::format(Eigen::add($a, $b));
        elseif ($op === "sub") $result = Eigen::format(Eigen::sub($a, $b));
        else $result = Eigen::format(Eigen::mul($a, $b));
    }
} catch (Throwable $e) {
    fwrite(STDERR, "error: " . $e->getMessage() . "\n");
    exit(1);
}
echo $result . "\n";
