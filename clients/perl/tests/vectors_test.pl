#!/usr/bin/env perl
# Runs the shared Eigen test vectors with plain Perl (no test framework).
# Usage: perl tests/vectors_test.pl [path-to-vectors.txt]
# Default path is <repo>/tests/vectors.txt, resolved relative to this
# script (../../tests/vectors.txt relative to the clients/perl directory).
use strict;
use warnings;
use FindBin qw($Bin);
require "$Bin/../eigen.pl";

my $path = $ARGV[0] // "$Bin/../../../tests/vectors.txt";
open(my $fh, '<', $path) or do {
    print STDERR "error: cannot open vectors file '$path': $!\n";
    exit 1;
};
my @tokens;
while (my $line = <$fh>) {
    $line =~ s/\r$//;
    next if $line =~ /\A\s*#/;
    push @tokens, split(/\s+/, $line);
}
close $fh;
@tokens = grep { $_ ne '' } @tokens;

my $pos = 0;
sub peek_tok { return $tokens[$pos]; }
sub next_tok { my $t = $tokens[$pos]; $pos++; return $t; }
sub parse_num {
    my ($tok) = @_;
    die "malformed number in vectors file\n"
        if !defined $tok || $tok !~ /\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/;
    return $tok + 0.0;
}
sub read_matrix {
    my $rows = int(parse_num(next_tok()));
    my $cols = int(parse_num(next_tok()));
    die "malformed matrix dimensions in vectors file\n" if $rows <= 0 || $cols <= 0;
    my @m;
    for (1 .. $rows) {
        my @row = map { parse_num(next_tok()) } 1 .. $cols;
        push @m, \@row;
    }
    return \@m;
}
sub matrices_close {
    my ($got, $expected, $tol) = @_;
    return 0 if ref($got) ne 'ARRAY' || @$got != @$expected;
    for my $i (0 .. $#$expected) {
        return 0 if ref($got->[$i]) ne 'ARRAY' || @{$got->[$i]} != @{$expected->[$i]};
        for my $j (0 .. $#{$expected->[$i]}) {
            my $v = $got->[$i][$j];
            return 0 if !defined $v || ref $v || "$v" =~ /^(?:inf|-inf|nan)$/i || $v != $v;
            return 0 if abs($v - $expected->[$i][$j]) > $tol;
        }
    }
    return 1;
}

my ($passed, $failed) = (0, 0);
while (defined peek_tok()) {
    my $kw = next_tok();
    if ($kw ne 'case') {
        print STDERR "error: expected 'case', got '$kw'\n";
        exit 1;
    }
    my $name = next_tok();
    my $op = next_tok();
    my $status = next_tok();
    my $tol = 1e-9;
    my $scalar;
    while (defined peek_tok() && peek_tok() =~ /\A\w+=/) {
        my $kv = next_tok();
        my ($k, $v) = split(/=/, $kv, 2);
        $tol = $v + 0.0 if $k eq 'tol';
        $scalar = $v + 0.0 if $k eq 'scalar';
    }
    die "expected 'a' in case $name\n" unless next_tok() eq 'a';
    my $a = read_matrix();
    my $b;
    if (defined peek_tok() && peek_tok() eq 'b') { next_tok(); $b = read_matrix(); }
    my $expected;
    if (defined peek_tok() && peek_tok() eq 'expect') { next_tok(); $expected = read_matrix(); }
    next_tok() if defined peek_tok() && peek_tok() eq 'end';

    my $result;
    my $ok_call = eval {
        if    ($op eq 'add')       { $result = Eigen::add($a, $b); }
        elsif ($op eq 'sub')       { $result = Eigen::sub($a, $b); }
        elsif ($op eq 'mul')       { $result = Eigen::mul($a, $b); }
        elsif ($op eq 'scale')     { $result = Eigen::scale($a, $scalar); }
        elsif ($op eq 'transpose') { $result = Eigen::transpose($a); }
        elsif ($op eq 'det')       { $result = [[Eigen::det($a)]]; }
        elsif ($op eq 'inverse')   { $result = Eigen::inverse($a); }
        else { die "unknown op '$op'\n"; }
        1;
    };

    my $case_ok;
    if ($status eq 'error') { $case_ok = !$ok_call; }
    elsif ($status eq 'ok') { $case_ok = $ok_call && matrices_close($result, $expected, $tol); }
    else { $case_ok = 0; }

    if ($case_ok) { print "ok $name\n"; $passed++; }
    else { print "FAIL $name\n"; $failed++; }
}
print "$passed passed, $failed failed, " . ($passed + $failed) . " total\n";
exit($failed > 0 ? 1 : 0);
