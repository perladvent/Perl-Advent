#!/usr/bin/env perl
use v5.26;
use warnings;
use open qw(:std :encoding(UTF-8));
use utf8;

use Test::More;
use File::Temp qw(tempdir);
use File::Spec;
use FindBin;

# Run mkarchives with the repo root as cwd (it reads archives.yaml from
# there), silence its output, and return the raw wait status ($?).
sub run_in_repo {
    my ( $repo, @cmd ) = @_;
    my $pid = fork // die "fork failed: $!";
    if ( $pid == 0 ) {
        chdir $repo or die "chdir: $!";
        open STDOUT, '>', File::Spec->devnull;
        open STDERR, '>', File::Spec->devnull;
        exec @cmd;
        exit 127;
    }
    waitpid $pid, 0;
    return $?;
}

my $repo = "$FindBin::Bin/..";
my $out  = tempdir( 'mkarchives-XXXXXX', TMPDIR => 1, CLEANUP => 1 );

my $rc = run_in_repo( $repo, $^X, 'mkarchives', $out );
is( $rc, 0, 'mkarchives exited cleanly' ) or diag "rc=$rc";

my %titles;
for my $file (
    qw( archives.html archives-AZ.html archives-Yd.html archives-author.html ))
{
    subtest $file => sub {
        my $path = "$out/$file";
        open my $fh, '<', $path or do { fail("open $path: $!"); return };
        my $html = do { local $/; <$fh> };
        close $fh;

        like( $html, qr/\A<!DOCTYPE html>/, 'starts with HTML5 doctype' );
        like( $html, qr/<html lang="en">/,   'has <html lang="en">' );
        like( $html, qr/<meta charset="utf-8">/, 'has charset meta' );
        like(
            $html,
            qr/<meta name="viewport" content="width=device-width, initial-scale=1\.0">/,
            'has viewport meta'
        );

        my @titles = $html =~ m{<title>(.*?)</title>}gs;
        is( scalar @titles, 1, 'exactly one <title>' );
        $titles{$file} = $titles[0];
    };
}

my %seen;
$seen{$_}++ for grep {defined} values %titles;
is( scalar keys %seen, 4, 'all four pages have distinct titles' )
    or diag explain \%titles;

done_testing();
