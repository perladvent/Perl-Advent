#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Mojo::DOM;
use RenderArticles qw( render_articles );

# A republished article names its original with <a rel="canonical" href=...>
# in the body; page.mhtml then uses that URL for <link rel="canonical">.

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

my $out = render_articles( map { $_->[0] } @cases );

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
