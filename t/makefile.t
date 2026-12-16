#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use Path::Tiny qw( path );

my $root = path( $FindBin::Bin, '..' )->realpath;

# Issue #789: tear down a stale preview stack before bringing a new one up.
my @lines = `make -n --no-print-directory -C $root preview-docker ARTICLE=2026/articles/2026-12-01.pod`;
is( $?, 0, 'make -n preview-docker succeeds' );
my ($down) = grep { $lines[$_] =~ /--profile preview down --remove-orphans/ } 0 .. $#lines;
my ($up)   = grep { $lines[$_] =~ /--profile preview up preview/ } 0 .. $#lines;
ok( defined $down && defined $up && $down < $up, 'preview-docker runs preview-docker-down before up' );

done_testing;
