#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Mojo::DOM;
use RenderArticles qw( render_articles );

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

my $out = render_articles( map { qq{<img $_->[0] alt="banner">} } @cases );

for my $day ( 1 .. @cases ) {
    my ( $attrs, $want ) = @{ $cases[ $day - 1 ] };
    my $dom = Mojo::DOM->new( $out->child( sprintf '2026-12-%02d.html', $day )->slurp_utf8 );
    is $dom->at('meta[property="og:image"]')->attr('content'), $want, "og:image for <img $attrs>";
    is $dom->at('meta[name="twitter:image"]')->attr('content'), $want, "twitter:image for <img $attrs>";
}

done_testing;
