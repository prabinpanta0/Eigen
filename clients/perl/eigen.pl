# Pure-Perl (core only) dense matrix library.
# Matrices are arrayrefs of row arrayrefs of numbers: [[1,2],[3,4]].
# Load with: require ".../eigen.pl";  then call Eigen::add($a,$b) etc.
package Eigen;
use strict;
use warnings;

my $PIVOT_REL_TOL = 1e-12;
my $NUMBER_RE = qr/\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/;

sub _fail { my ($msg) = @_; die "$msg\n"; }

sub _is_number {
    my ($v) = @_;
    return 0 if !defined $v || ref $v;
    my $s = "$v";
    return 0 if $s =~ /inf|nan/i;
    return ($s =~ $NUMBER_RE) ? 1 : 0;
}

sub _is_finite {
    my ($v) = @_;
    return 0 if !_is_number($v);
    my $n = $v + 0.0;
    return 0 if $n != $n;               # NaN
    return 0 if "$n" =~ /inf|nan/i;
    return 1;
}

# Validate $m; return ($copy_with_floats, $rows, $cols).
sub _validate {
    my ($m) = @_;
    _fail("matrix must be a non-empty array of rows")
        if ref($m) ne 'ARRAY' || @$m == 0;
    my $cols;
    my @copy;
    for my $row (@$m) {
        _fail("matrix rows must be non-empty arrays of numbers")
            if ref($row) ne 'ARRAY' || @$row == 0;
        $cols //= scalar(@$row);
        _fail("ragged matrix: rows have different lengths")
            if @$row != $cols;
        my @out;
        for my $v (@$row) {
            _fail("matrix entry must be a finite number") if !_is_finite($v);
            push @out, $v + 0.0;
        }
        push @copy, \@out;
    }
    return (\@copy, scalar(@$m), $cols);
}

sub _shape { my ($r, $c) = @_; return "${r}x${c}"; }

sub _add {
    my ($a, $b) = @_;
    my ($ac, $ar, $acc) = _validate($a);
    my ($bc, $br, $bcc) = _validate($b);
    _fail("dimension mismatch in add: " . _shape($ar,$acc) . " vs " . _shape($br,$bcc))
        if $ar != $br || $acc != $bcc;
    my @out;
    for my $i (0 .. $ar-1) {
        my @row = map { $ac->[$i][$_] + $bc->[$i][$_] } 0 .. $acc-1;
        push @out, \@row;
    }
    return (_validate(\@out))[0];
}
*add = \&_add;

sub _sub {
    my ($a, $b) = @_;
    my ($ac, $ar, $acc) = _validate($a);
    my ($bc, $br, $bcc) = _validate($b);
    _fail("dimension mismatch in sub: " . _shape($ar,$acc) . " vs " . _shape($br,$bcc))
        if $ar != $br || $acc != $bcc;
    my @out;
    for my $i (0 .. $ar-1) {
        my @row = map { $ac->[$i][$_] - $bc->[$i][$_] } 0 .. $acc-1;
        push @out, \@row;
    }
    return (_validate(\@out))[0];
}
*sub = \&_sub;

sub _mul {
    my ($a, $b) = @_;
    my ($ac, $ar, $acc) = _validate($a);
    my ($bc, $br, $bcc) = _validate($b);
    _fail("dimension mismatch in mul: " . _shape($ar,$acc) . " vs " . _shape($br,$bcc))
        if $acc != $br;
    my @out = map { [ (0.0) x $bcc ] } 0 .. $ar-1;
    for my $i (0 .. $ar-1) {
        for my $k (0 .. $acc-1) {
            my $aik = $ac->[$i][$k];
            next if $aik == 0;
            for my $j (0 .. $bcc-1) {
                $out[$i][$j] += $aik * $bc->[$k][$j];
            }
        }
    }
    return (_validate(\@out))[0];
}
*mul = \&_mul;

sub _scale {
    my ($a, $s) = @_;
    my ($ac, $ar, $acc) = _validate($a);
    _fail("scalar must be a finite number") if !_is_finite($s);
    $s = $s + 0.0;
    my @out;
    for my $i (0 .. $ar-1) {
        my @row = map { $ac->[$i][$_] * $s } 0 .. $acc-1;
        push @out, \@row;
    }
    return (_validate(\@out))[0];
}
*scale = \&_scale;

sub _transpose {
    my ($a) = @_;
    my ($ac, $ar, $acc) = _validate($a);
    my @out;
    for my $j (0 .. $acc-1) {
        my @row = map { $ac->[$_][$j] } 0 .. $ar-1;
        push @out, \@row;
    }
    return (_validate(\@out))[0];
}
*transpose = \&_transpose;

sub _require_square {
    my ($a, $op) = @_;
    my ($copy, $rows, $cols) = _validate($a);
    _fail("$op requires a square matrix, got " . _shape($rows,$cols))
        if $rows != $cols;
    return ($copy, $rows);
}

# eps = 1e-12 * max|entry| of input (0 if all zero; zero pivot <= eps is singular).
sub _pivot_eps {
    my ($a, $n) = @_;
    my $scale = 0.0;
    for my $i (0 .. $n-1) {
        for my $j (0 .. $n-1) {
            my $v = abs($a->[$i][$j]);
            $scale = $v if $v > $scale;
        }
    }
    return $PIVOT_REL_TOL * $scale;
}

sub _det {
    my ($a) = @_;
    my ($m, $n) = _require_square($a, "det");
    my $eps = _pivot_eps($m, $n);
    my $result = 1.0;
    for my $col (0 .. $n-1) {
        my $pivot = $col;
        my $best = abs($m->[$col][$col]);
        for my $r ($col+1 .. $n-1) {
            my $v = abs($m->[$r][$col]);
            if ($v > $best) { $best = $v; $pivot = $r; }
        }
        return 0.0 if $best <= $eps;
        if ($pivot != $col) {
            @{$m}[$col,$pivot] = @{$m}[$pivot,$col];
            $result = -$result;
        }
        my $piv = $m->[$col][$col];
        $result *= $piv;
        for my $r ($col+1 .. $n-1) {
            my $factor = $m->[$r][$col] / $piv;
            next if $factor == 0;
            for my $j ($col .. $n-1) {
                $m->[$r][$j] -= $factor * $m->[$col][$j];
            }
        }
    }
    _fail("det result must be a finite number") if !_is_finite($result);
    return $result + 0.0;
}
*det = \&_det;
*determinant = \&_det;

sub _inverse {
    my ($a) = @_;
    my ($m, $n) = _require_square($a, "inverse");
    my $eps = _pivot_eps($m, $n);
    my @aug;
    for my $i (0 .. $n-1) {
        my @row;
        push @row, @{$m->[$i]};
        for my $j (0 .. $n-1) { push @row, ($i == $j ? 1.0 : 0.0); }
        push @aug, \@row;
    }
    for my $col (0 .. $n-1) {
        my $pivot = $col;
        my $best = abs($aug[$col][$col]);
        for my $r ($col+1 .. $n-1) {
            my $v = abs($aug[$r][$col]);
            if ($v > $best) { $best = $v; $pivot = $r; }
        }
        _fail("singular matrix: no inverse exists") if $best <= $eps;
        if ($pivot != $col) {
            @aug[$col,$pivot] = @aug[$pivot,$col];
        }
        my $piv = $aug[$col][$col];
        for my $j (0 .. 2*$n-1) { $aug[$col][$j] /= $piv; }
        for my $r (0 .. $n-1) {
            next if $r == $col;
            my $factor = $aug[$r][$col];
            next if $factor == 0;
            for my $j (0 .. 2*$n-1) {
                $aug[$r][$j] -= $factor * $aug[$col][$j];
            }
        }
    }
    my @out;
    for my $i (0 .. $n-1) {
        my @row = @{$aug[$i]}[$n .. 2*$n-1];
        push @out, \@row;
    }
    return (_validate(\@out))[0];
}
*inverse = \&_inverse;
*inv = \&_inverse;

sub _format_number {
    my ($value) = @_;
    _fail("value to format must be a finite number") if !_is_finite($value);
    my $f = $value + 0.0;
    return "0" if $f == 0;
    if (abs($f) < 1e15 && $f == int($f)) {
        return sprintf("%.0f", $f);
    }
    return sprintf("%.12g", $f);
}
*format_number = \&_format_number;

sub _format {
    my ($m) = @_;
    my ($copy) = _validate($m);
    return join(";", map { join(",", map { _format_number($_) } @$_) } @$copy);
}
*format = \&_format;

sub _trim {
    my ($s) = @_;
    $s =~ s/\A\s+//; $s =~ s/\s+\z//;
    return $s;
}

sub _parse_number_token {
    my ($token) = @_;
    my $t = _trim($token);
    _fail("empty entry in matrix literal") if $t eq "";
    _fail("bad number '$t' in matrix literal") if $t !~ $NUMBER_RE;
    my $v = $t + 0.0;
    _fail("bad number '$t' in matrix literal") if !_is_finite($v);
    return $v;
}
*parse_number_token = \&_parse_number_token;

# Accepts "1,2;3,4", "[1,2;3,4]" and "[[1,2],[3,4]]".
sub _parse_literal {
    my ($s) = @_;
    _fail("matrix literal must be a string") if !defined $s || ref $s;
    my $text = _trim("$s");
    _fail("empty matrix literal") if $text eq "";
    my @row_texts;
    if (substr($text, 0, 1) eq "[") {
        _fail("malformed bracketed matrix literal") if substr($text, -1) ne "]";
        my $inner = _trim(substr($text, 1, length($text) - 2));
        if (substr($inner, 0, 1) eq "[") {
            my $transformed = $inner;
            $transformed =~ s/\]\s*,\s*\[/;/g;
            my $nopen  = () = $transformed =~ /\[/g;
            my $nclose = () = $transformed =~ /\]/g;
            _fail("malformed bracketed matrix literal")
                if $nopen != 1 || $nclose != 1
                || substr($transformed, 0, 1) ne "["
                || substr($transformed, -1) ne "]";
            my $inner2 = substr($transformed, 1, length($transformed) - 2);
            _fail("malformed bracketed matrix literal")
                if $inner2 =~ /\[/ || $inner2 =~ /\]/;
            @row_texts = split(/;/, $inner2, -1);
        } else {
            _fail("malformed bracketed matrix literal")
                if $inner =~ /\[/ || $inner =~ /\]/;
            @row_texts = split(/;/, $inner, -1);
        }
    } elsif ($text =~ /\[/ || $text =~ /\]/) {
        _fail("malformed matrix literal");
    } else {
        @row_texts = split(/;/, $text, -1);
    }
    my @rows;
    for my $row_text (@row_texts) {
        _fail("empty row in matrix literal") if _trim($row_text) eq "";
        my @row = map { _parse_number_token($_) } split(/,/, $row_text, -1);
        push @rows, \@row;
    }
    return (_validate(\@rows))[0];
}
*parse_literal = \&_parse_literal;

1;
