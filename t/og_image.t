#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use File::Temp qw( tempdir );
use Mojo::DOM;
use Path::Tiny qw( path );

my $root = path( $FindBin::Bin, '..' )->realpath;
my $tmp  = path( tempdir( CLEANUP => 1 ) );
my $default = 'https://perladvent.org/2026/og-default.png';

# [ <img> attributes, expected og:image ], one article per day.
my @cases = (
    [ 'src="banner.png"', 'https://perladvent.org/2026/banner.png' ],
    [ 'src="b.png" data-og-image="https://perladvent.org/2025/card.png"',
      'https://perladvent.org/2025/card.png' ],
    [ 'src="b.png" data-og-image="https://example.com/x.png"', $default ],
    [ 'src="b.png" data-og-image="https://perladvent.org.evil.example/x.png"', $default ],
    [ 'src="b.png" data-og-image="http://perladvent.org/2025/card.png"', $default ],
);

my $articles = $tmp->child('articles');
$articles->mkpath;
for my $day ( 1 .. @cases ) {
    $articles->child( sprintf '2026-12-%02d.pod', $day )->spew_utf8(<<"POD");
Title: Door $day
Topic: Test::More
Author: Test <test\@example.com>

=pod

Hello.

=for html
  <img $cases[$day-1][0] alt="banner">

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
    my ( $attrs, $want ) = @{ $cases[ $day - 1 ] };
    my $dom = Mojo::DOM->new( $out->child( sprintf '2026-12-%02d.html', $day )->slurp_utf8 );
    is $dom->at('meta[property="og:image"]')->attr('content'), $want, "og:image for <img $attrs>";
    is $dom->at('meta[name="twitter:image"]')->attr('content'), $want, "twitter:image for <img $attrs>";
}

done_testing;
