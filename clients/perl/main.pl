#!/usr/bin/env perl
# CLI: perl main.pl <op> <a> [b]  |  perl main.pl scale <scalar> <a>
# ops: add sub mul scale transpose det inverse; scale takes a scalar first.
# Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
use strict;
use warnings;
use FindBin qw($Bin);
require "$Bin/eigen.pl";

sub usage {
    print STDERR "usage: perl main.pl <op> <a> [b]\n";
    print STDERR "       perl main.pl scale <scalar> <a>\n";
    print STDERR "ops: add sub mul scale transpose det inverse\n";
    exit 2;
}

my $op = $ARGV[0];
usage() if !defined $op;
my %arity = (add=>3, sub=>3, mul=>3, scale=>3, transpose=>2, det=>2, inverse=>2);
usage() if !exists $arity{$op} || @ARGV != $arity{$op};

my $result = eval {
    if ($op eq "scale") {
        my $tok = $ARGV[1];
        $tok =~ s/\A\s+//; $tok =~ s/\s+\z//;
        die "invalid scalar '$ARGV[1]'\n" unless $tok =~ /\A[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?\z/;
        my $scalar = $tok + 0.0;
        die "invalid scalar '$ARGV[1]'\n" if "$scalar" =~ /inf|nan/i;
        Eigen::format(Eigen::scale(Eigen::parse_literal($ARGV[2]), $scalar));
    } elsif ($op eq "det") {
        Eigen::format_number(Eigen::det(Eigen::parse_literal($ARGV[1])));
    } elsif ($op eq "transpose") {
        Eigen::format(Eigen::transpose(Eigen::parse_literal($ARGV[1])));
    } elsif ($op eq "inverse") {
        Eigen::format(Eigen::inverse(Eigen::parse_literal($ARGV[1])));
    } elsif ($op eq "add") {
        Eigen::format(Eigen::add(Eigen::parse_literal($ARGV[1]), Eigen::parse_literal($ARGV[2])));
    } elsif ($op eq "sub") {
        Eigen::format(Eigen::sub(Eigen::parse_literal($ARGV[1]), Eigen::parse_literal($ARGV[2])));
    } else { # mul
        Eigen::format(Eigen::mul(Eigen::parse_literal($ARGV[1]), Eigen::parse_literal($ARGV[2])));
    }
};
if ($@) {
    my $msg = $@; chomp $msg;
    print STDERR "error: $msg\n";
    exit 1;
}
print "$result\n";
