#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use File::Temp qw( tempdir );
use Mojo::DOM;
use Path::Tiny qw( path );

# A republished article names its original with <a rel="canonical" href=...>
# in the body; page.mhtml then uses that URL for <link rel="canonical">.

my $root = path( $FindBin::Bin, '..' )->realpath;
my $tmp  = path( tempdir( CLEANUP => 1 ) );

# [ body HTML, expected canonical (undef: the article's own URL) ], one
# article per day.
my @cases = (
    [ '<p>No original.</p>', undef ],
    [ '<a href="https://example.com/post">elsewhere</a>', undef ],
    [ '<a rel="canonical" href="https://example.com/post">original</a>',
      'https://example.com/post' ],
    [ '<a href="https://example.com/post" rel="canonical">original</a>',
      'https://example.com/post' ],
    [ '<a rel="canonical" href="https://example.com/?a=1&amp;b=2">original</a>',
      'https://example.com/?a=1&b=2' ],
    [ '<a rel="canonical" href="http://example.com/post">original</a>', undef ],
    [ '<a rel="canonical" href="/2025/2025-12-01.html">original</a>', undef ],
);

my $articles = $tmp->child('articles');
$articles->mkpath;
for my $day ( 1 .. @cases ) {
    $articles->child( sprintf '2026-12-%02d.pod', $day )->spew_utf8(<<"POD");
Title: Door $day
Topic: Test::More
Author: Test <test\@example.com>

=pod

=for html
  $cases[$day-1][0]

=cut
POD
}

# Render from inside 2026/ so share_dir = share loads the year-local templates.
my $ini = $tmp->child('advent.ini');
$ini->spew_utf8( $root->child( '2026', 'advent.ini' )->slurp_utf8
        =~ s{^article_dir.*$}{article_dir = $articles}mr );
my $out = $tmp->child('out');
is system( 'bash', '-c', 'source "$1" && cd "$2" && advcal -c "$3" -o "$4" --today 2026-12-25 >/dev/null 2>&1',
    '_', $root->child( 'script', 'use-forks.sh' ), $root->child('2026'), $ini, $out ), 0,
    'advcal renders the articles';

for my $day ( 1 .. @cases ) {
    my ( $body, $want ) = @{ $cases[ $day - 1 ] };
    my $file = sprintf '2026-12-%02d.html', $day;
    my $own  = "https://perladvent.org/2026/$file";
    my $dom  = Mojo::DOM->new( $out->child($file)->slurp_utf8 );
    is $dom->at('link[rel=canonical]')->attr('href'), $want // $own, "canonical for $body";
    is $dom->at('meta[property="og:url"]')->attr('content'), $own, '... og:url stays ours';
}

my $index = Mojo::DOM->new( $out->child('index.html')->slurp_utf8 );
is $index->at('link[rel=canonical]')->attr('href'), 'https://perladvent.org/2026/',
    'the calendar index is its own canonical';

done_testing;
