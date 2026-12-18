#!/usr/bin/env perl
use v5.26;
use warnings;

use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Mojo::DOM;
use RenderArticles qw( render_articles );

my $out = render_articles(
    qq{<figure class="lead">\n    <img src="lead.jpg" alt="lead">\n    <figcaption>Credit <a href="https://example.com/">source</a></figcaption>\n  </figure>},
    '<img src="lead.jpg" alt="lead"> <figure><img src="later.jpg" alt="later"><figcaption>Later</figcaption></figure>',
);

sub dom {
    Mojo::DOM->new( $out->child( sprintf '2026-12-%02d.html', shift )->slurp_utf8 );
}

my $captioned = dom(1);
is $captioned->at('.feature-image img')->attr('src'), 'lead.jpg', 'figure-wrapped first image is the banner';
is $captioned->at('.feature-image img')->next->tag, 'figcaption', 'its caption sits under the banner';
is $captioned->at('.feature-image figcaption')->all_text, 'Credit source', 'with the caption text';
is $captioned->at('.feature-image figcaption a')->attr('href'), 'https://example.com/', 'caption markup is kept';
is $captioned->find('.pod figure, .pod figcaption')->size, 0, 'and leaves the body';

my $later = dom(2);
is $later->at('.feature-image img')->attr('src'), 'lead.jpg', 'plain first image is the banner';
ok !$later->at('.feature-image figcaption'), 'a later figure does not lend it a caption';
is $later->at('.pod figure figcaption')->all_text, 'Later', 'the later figure stays in the body';

done_testing;
