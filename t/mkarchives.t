#!/usr/bin/env perl
use v5.26;
use warnings;
use open qw(:std :encoding(UTF-8));
use utf8;

use Test::More;
use File::Temp qw(tempdir);
use File::Spec;
use FindBin;
use Mojo::DOM;

# Run mkarchives with the repo root as cwd (it reads archives.yaml from
# there), send its STDERR to $err_file, and return the raw wait status ($?).
sub run_in_repo {
    my ( $repo, $err_file, @cmd ) = @_;
    my $pid = fork // die "fork failed: $!";
    if ( $pid == 0 ) {
        chdir $repo or die "chdir: $!";
        open STDOUT, '>', File::Spec->devnull;
        open STDERR, '>', $err_file;
        exec @cmd;
        exit 127;
    }
    waitpid $pid, 0;
    return $?;
}

sub slurp {
    my ($path) = @_;
    open my $fh, '<', $path or return;
    local $/;
    return scalar <$fh>;
}

my $repo = "$FindBin::Bin/..";
my $out  = tempdir( 'mkarchives-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
my $err  = "$out/stderr.txt";

my $rc = run_in_repo( $repo, $err, $^X, 'mkarchives', $out );
is( $rc, 0, 'mkarchives exited cleanly' )
    or diag "rc=$rc\n", slurp($err) // '';

# Each page's title must name what that page lists, so swapping two titles
# fails even though all four would still be distinct.
my %page = (
    'archives.html'        => qr/all years/i,
    'archives-AZ.html'     => qr/alphabetical/i,
    'archives-Yd.html'     => qr/chronological/i,
    'archives-author.html' => qr/author/i,
);

my ( %titles, %descriptions );
for my $file ( sort keys %page ) {
    subtest $file => sub {
        my $html = slurp("$out/$file");
        ok( defined $html, "read $file" ) or return;

        like( $html, qr/\A<!DOCTYPE html>/i, 'starts with HTML5 doctype' );

        my $dom  = Mojo::DOM->new($html);
        my $head = $dom->at('html > head');
        ok( $head, '<head> present' ) or return;

        is( $dom->at('html')->attr('lang'), 'en', 'html lang=en' );
        is( lc( $head->at('meta[charset]')->attr('charset') // q{} ),
            'utf-8', 'charset meta in head' );

        my $vp = $head->find('meta[name="viewport"]');
        is( $vp->size, 1, 'exactly one viewport meta, in head' );
        like( $vp->first->attr('content') // q{},
            qr/\bwidth=device-width\b/, 'viewport sets device width' );

        my $t = $head->find('title');
        is( $t->size, 1, 'exactly one title, in head' );
        is( $dom->find('title')->size, 1, 'no stray title outside head' );
        my $title = $t->first->text;
        like( $title, qr/\APerl Advent Calendar Archives — \S/,
            'title keeps brand prefix and em dash' );
        like( $title, $page{$file}, 'title names this page' );
        $titles{$file} = $title;

        is( $head->at('link[rel="canonical"]')->attr('href'),
            "https://perladvent.org/$file", 'canonical points at this page' );

        my $desc = $head->at('meta[name="description"]');
        ok( $desc && ( $desc->attr('content') // q{} ) =~ /\S/,
            'non-empty meta description' );
        $descriptions{$file} = $desc && $desc->attr('content');
    };
}

for ( [ titles => \%titles ], [ descriptions => \%descriptions ] ) {
    my ( $what, $by_file ) = @$_;
    my %seen;
    $seen{$_}++ for grep {defined} values %$by_file;
    is( scalar keys %seen, scalar keys %page, "all pages have distinct $what" )
        or diag explain $by_file;
}

done_testing();
