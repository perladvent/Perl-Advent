#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use Path::Tiny qw( path );

my $root = path( $FindBin::Bin, '..' )->realpath;

# Issue #789: tear down a stale preview stack before bringing a new one up.
open my $fh, '-|', 'make', '-n', '--no-print-directory', '-C', "$root",
    'preview-docker', 'ARTICLE=2026/articles/2026-12-01.pod'
    or die "Cannot run make: $!";
my @lines = <$fh>;
close $fh;
is( $?, 0, 'make -n preview-docker succeeds' );

my %at;
for my $i ( reverse 0 .. $#lines ) {
    $at{image} = $i if $lines[$i] =~ m{script/docker-image\.sh};
    $at{down}  = $i if $lines[$i] =~ /--profile preview down --remove-orphans/;
    $at{up}    = $i if $lines[$i] =~ /--profile preview up preview/;
}
ok( defined $at{$_}, "preview-docker runs the $_ step" ) for qw( image down up );

# Teardown follows the image fetch; make stops at a failing recipe line, so a failed fetch never reaches it.
SKIP: {
    skip 'a step is missing', 2 if grep { !defined $at{$_} } qw( image down up );
    cmp_ok( $at{image}, '<', $at{down}, 'image fetch before teardown' );
    cmp_ok( $at{down},  '<', $at{up},   'teardown before up' );
}

done_testing;
