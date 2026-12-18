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
    '<figure><img src="lead.jpg" alt="lead"><figcaption>A</figcaption><p>note</p></figure> <figure><img src="later.jpg" alt="later"><figcaption>B</figcaption></figure>',
    '<p>Intro</p> <figure><img src="lead.jpg" alt="lead"><figcaption>C</figcaption></figure>',
);

sub dom {
    Mojo::DOM->new( $out->child( sprintf '2026-12-%02d.html', shift )->slurp_utf8 );
}

my $captioned = dom(1);
is $captioned->at('.feature-image img')->attr('src'), 'lead.jpg', 'figure-wrapped first image is the banner';
ok $captioned->at('.feature-image img + figcaption'), 'its caption sits under the banner';
is $captioned->at('.feature-image figcaption')->all_text, 'Credit source', 'with the caption text';
is $captioned->at('.feature-image figcaption a')->attr('href'), 'https://example.com/', 'caption markup is kept';
ok $captioned->at('.pod'), 'the body container survives the unwrap';
is $captioned->find('.pod figure, .pod figcaption, .pod img')->size, 0, 'and leaves the body';

my $later = dom(2);
is $later->at('.feature-image img')->attr('src'), 'lead.jpg', 'plain first image is the banner';
ok !$later->at('.feature-image figcaption'), 'a later figure does not lend it a caption';
is $later->at('.pod figure figcaption')->all_text, 'Later', 'the later figure stays in the body';

my $runaway = dom(3);
is $runaway->at('.feature-image img')->attr('src'), 'lead.jpg', 'the lead image is still the banner';
ok !$runaway->at('.feature-image figcaption'), 'a caption that does not end its figure stays put';
is $runaway->find('.pod figcaption')->map('all_text')->join(','), 'A,B', 'without swallowing the next figure';
ok $runaway->at('.pod img[src="later.jpg"]'), 'whose image stays in the body';
ok !$runaway->at('.pod img[src="lead.jpg"]'), 'while the banner image leaves it';

my $intro = dom(4);
is $intro->at('.feature-image figcaption')->all_text, 'C', 'a figure after leading text still lends its caption';
is $intro->find('.pod p')->map('all_text')->join(','), 'Intro', 'and only the leading text stays';
is $intro->find('.pod figure, .pod figcaption, .pod img')->size, 0, 'while the figure leaves the body';

done_testing;
