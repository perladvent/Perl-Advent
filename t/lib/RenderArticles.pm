package RenderArticles;
use v5.26;
use warnings;

use Exporter qw( import );
use File::Temp qw( tempdir );
use IPC::Run3 qw( run3 );
use Path::Tiny qw( path );
use Test::More;

our @EXPORT_OK = qw( render_articles );

my $root = path(__FILE__)->realpath->parent(3);

# Renders one article per HTML snippet, as 2026-12-01, 2026-12-02, ..., with
# the 2026 templates and the inc/ forks, and returns the output directory.
# Records a test that advcal succeeded, showing its output if it didn't.
sub render_articles {
    my @html = @_;
    my $tmp  = path( tempdir( CLEANUP => 1 ) );

    my $articles = $tmp->child('articles');
    $articles->mkpath;
    for my $day ( 1 .. @html ) {
        $articles->child( sprintf '2026-12-%02d.pod', $day )->spew_utf8(<<"POD");
Title: Door $day
Topic: Test::More
Author: Test <test\@example.com>

=pod

=for html
  $html[$day-1]

=cut
POD
    }

    my $ini = $tmp->child('advent.ini');
    $ini->spew_utf8( $root->child( '2026', 'advent.ini' )->slurp_utf8
            =~ s{^article_dir.*$}{article_dir = $articles}mr );

    # bash only to source use-forks.sh, so the fork setup lives in one place.
    # advcal runs from inside 2026/ so share_dir = share loads its templates.
    my $out = $tmp->child('out');
    run3 [ 'bash', '-c',
           'source "$1" && cd "$2" && exec advcal -c "$3" -o "$4" --today 2026-12-25',
           '_', $root->child( 'script', 'use-forks.sh' ), $root->child('2026'), $ini, $out ],
        \undef, \my $stdout, \my $stderr;
    is $?, 0, 'advcal renders the articles'
        or diag "stdout:\n$stdout\nstderr:\n$stderr";

    return $out;
}

1;
