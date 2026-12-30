#!/usr/bin/env perl
use v5.26;
use warnings;
use open qw(:std :encoding(UTF-8));

use Test::More;
use FindBin;
use Mojo::DOM;
use Path::Tiny qw( path );

my $root = path( $FindBin::Bin, '..' );

sub slurp { $root->child(@_)->slurp_utf8 }

subtest 'CNAME' => sub {
    is slurp('CNAME'), "perladvent.org\n", 'CNAME names the custom domain';
};

subtest 'build-site.sh deploys root files' => sub {
    my $build = slurp( 'script', 'build-site.sh' );
    like $build, qr{^cp CNAME out/$}m,          'copies CNAME into out/';
    like $build, qr{^cp \./\*\.html out/$}m,    'copies root *.html (404.html) into out/';
};

subtest 'build-site.sh copies static assets after advcal' => sub {
    my $build = slurp( 'script', 'build-site.sh' );
    # advcal rmtree's its output dir, so an earlier copy would be wiped.
    my $last_advcal = 0;
    $last_advcal = $-[0] while $build =~ /^\s*advcal /mg;
    my $copy = index $build, 'cp -R "$asset_dir/." "../$target/"';
    ok $last_advcal, 'finds advcal';
    isnt $copy, -1, 'finds the share/static copy';
    cmp_ok $copy, '>', $last_advcal, 'copies share/static after both advcal runs';
};

# Every root-absolute URL a page loads or links to, from attributes and CSS.
sub urls {
    my ($dom) = @_;
    my @urls = ( $dom->find('[href]')->map( attr => 'href' )->each,
                 $dom->find('[src]')->map( attr => 'src' )->each );
    push @urls, $_->text =~ m{url\(\s*["']?([^"')\s]+)}g for $dom->find('style')->each;
    return { map { $_ => 1 } @urls };
}

# What every root page needs in its <head>.
sub head_ok {
    my ($dom) = @_;
    is $dom->at('html')->attr('lang'), 'en', 'has lang';
    is $dom->at('meta[charset]')->attr('charset'), 'UTF-8', 'has charset';
    ok $dom->at('meta[name=viewport]'), 'has viewport';
    like $dom->at('title')->text, qr/\S/, 'has title';
    is $dom->at('link[rel=stylesheet]')->attr('href'), '/2026/style.css',
        'uses the 2026 theme stylesheet';
}

subtest '404.html' => sub {
    my $dom = Mojo::DOM->new( slurp('404.html') );
    head_ok($dom);
    is $dom->at('meta[name=robots]')->attr('content'), 'noindex', 'is noindex';

    my $url = urls($dom);
    ok $url->{$_}, "links to $_" for qw( / /archives.html /archives-AZ.html );

    # GitHub Pages serves the 404 at the requested path, so a relative URL
    # would resolve against e.g. /2019/missing/ and break.
    like $_, qr{^/}, "$_ is root-absolute" for sort keys %$url;

    # Assets must exist in the build: /YEAR/style.css is rendered from
    # YEAR/share/templates/, other /YEAR/x comes from YEAR/share/static/x, and
    # root files are copied as-is.
    for my $u ( grep { m{\.(?:css|ico)$} } sort keys %$url ) {
        my $src
            = $u =~ m{^/(\d{4})/(style\.css)$} ? $root->child( $1, 'share', 'templates', $2 )
            : $u =~ m{^/(\d{4})/([^/]+)$}      ? $root->child( $1, 'share', 'static',    $2 )
            :                                    $root->child( substr( $u, 1 ) );
        ok $src->exists, "$u exists in the repo";
    }
};

subtest 'index.html' => sub {
    my $dom = Mojo::DOM->new( slurp('index.html') );
    head_ok($dom);
    ok !$dom->at('meta[name=robots]'), 'is indexable';

    my $url = urls($dom);
    ok $url->{$_}, "links to $_"
        for qw( /archives.html /archives-AZ.html /FAQ-submit.html /FAQ.html /contact.html );

    is $dom->at('link[rel=alternate][type="application/atom+xml"]')->attr('href'),
        '/atom.xml', 'advertises the root feed';
    is $dom->at('a#feed')->attr('href'), '/atom.xml', 'links readers to the root feed';
    is $dom->at('link[rel=canonical]')->attr('href'), 'https://perladvent.org/',
        'declares the bare root as canonical';
    like $dom->at('meta[name=description]')->attr('content'), qr/\S/, 'has a description';
    is $dom->at('meta[property="og:image"]')->attr('content'),
        'https://perladvent.org/2026/og-default.png', 'shares with the 2026 card image';
    ok -e $root->child(qw( 2026 share static og-default.png )), 'that image is in the build';
};

subtest 'root feed' => sub {
    like slurp( 'script', 'build-site.sh' ), qr{^script/root-feed\.sh out$}m,
        'build-site.sh publishes the root feed';

    for my $page ( ['in-season.html'], [qw( 2026 share templates page.mhtml )] ) {
        my $dom = Mojo::DOM->new( slurp(@$page) );
        is $dom->at('link[rel=alternate][type="application/atom+xml"]')->attr('href'),
            '/atom.xml',
            "$page->[-1] advertises the root feed";
    }

    my $script = $root->child( 'script', 'root-feed.sh' );
    my $out    = Path::Tiny->tempdir;
    is system( $script, "$out" ), 0, 'succeeds without any year feed';
    ok !$out->child('atom.xml')->exists, 'and writes no root feed';

    # advcal's start tag and attribute order; the summary quotes a self link
    # and an id, escaped.
    my $summary = '&lt;link href=&quot;https://perladvent.org/2026/atom.xml&quot; rel=&quot;self&quot;/&gt;&lt;id&gt;x&lt;/id&gt;';
    for my $year ( 2025, 2026 ) {
        $out->child( $year, 'atom.xml' )->touchpath->spew_utf8(<<"XML");
<feed xmlns="http://www.w3.org/2005/Atom"><id>https://perladvent.org/$year/</id>
<link href="https://perladvent.org/$year/atom.xml" rel="self"/>
<entry><id>https://perladvent.org/$year/$year-12-01.html</id><summary>$summary</summary></entry></feed>
XML
    }
    is system( $script, "$out" ), 0, 'runs on a build';
    my $xml  = $out->child('atom.xml')->slurp_utf8;
    my $atom = Mojo::DOM->new->xml(1)->parse($xml);
    is $atom->at('feed')->attr('xml:base'), 'https://perladvent.org/2026/',
        'copies the newest year, resolving relative URLs against it';
    is $atom->at('feed > id')->text, 'https://perladvent.org/', 'gives the feed a stable id';
    is $atom->at('entry > id')->text, 'https://perladvent.org/2026/2026-12-01.html',
        'leaves entry ids alone';
    is $atom->at('feed > link[rel=self]')->attr('href'), 'https://perladvent.org/atom.xml',
        'points the self link at the root feed';
    like $xml, qr{\Q<summary>$summary</summary>}, 'leaves escaped entry content alone';
    is $out->child('RSS.xml')->slurp_utf8, $xml, 'RSS.xml is the same feed';
    ok !$out->child('atom.xml.tmp')->exists, 'leaves no temp file behind';

    # Each fixture lacks only the element its rewrite needs.
    for my $case (
        [ 'no <feed>',    '<rss><id>x</id><link rel="self" href="x"/></rss>' ],
        [ 'no <id>',      '<feed><link rel="self" href="x"/></feed>' ],
        [ 'no self link', '<feed><id>x</id></feed>' ],
    ) {
        my ( $msg, $fixture ) = @$case;
        $out->child( 2027, 'atom.xml' )->touchpath->spew_utf8($fixture);
        my $err = `$script $out 2>&1`;
        isnt $?, 0, "fails on a feed with $msg";
        like $err, qr/\Q$msg\E/, '... and says why';
        ok !$out->child('atom.xml.tmp')->exists, '... and leaves no temp file';
    }
    is $out->child('RSS.xml')->slurp_utf8,  $xml, 'and keeps the last good RSS.xml';
    is $out->child('atom.xml')->slurp_utf8, $xml, 'and the last good atom.xml';

    isnt system("$script >/dev/null 2>&1"), 0, 'refuses a missing argument';
};

subtest '2026 page template links to the archives' => sub {
    my $dom = Mojo::DOM->new( slurp(qw( 2026 share templates page.mhtml )) );
    ok $dom->at('#tagline a[href="/archives.html"]'), 'tagline links to /archives.html';
};

subtest 'robots.txt and sitemap' => sub {
    my $build = slurp( 'script', 'build-site.sh' );
    like $build, qr{^cp robots\.txt out/$}m,    'build-site.sh copies robots.txt into out/';
    like $build, qr{^script/sitemap\.pl out\n\z}m, 'build-site.sh writes the sitemap last';
    my $robots = slurp('robots.txt');
    like $robots, qr{^Sitemap: https://perladvent\.org/sitemap\.xml$}m,
        'robots.txt points crawlers at the sitemap';
    unlike $robots, qr{^Disallow:[ \t]*\S}m, 'robots.txt disallows no path';

    my $script = $root->child( 'script', 'sitemap.pl' );
    my $out    = Path::Tiny->tempdir;
    $out->child(@$_)->touchpath->spew_utf8('<html></html>')
        for ['index.html'], [qw( 2026 index.html )], [qw( 2026 2026-12-01.html )];
    $out->child(qw( 2000 01 index.html ))->touchpath
        ->spew_utf8('<meta http-equiv="refresh" content="0;url=../1/">');
    $out->child('in-season.html')->spew_utf8('<meta http-equiv="refresh" content="0; URL=2026" />');
    $out->child('404.html')->spew_utf8('<meta name="robots" content="noindex">');
    $out->child(qw( 2026 2026-12-02.html ))->spew_utf8('<meta name="robots" content="nofollow">');
    $out->child(qw( 2026 2026-12-03.html ))
        ->spew_utf8('<meta name="robots" content="all"><meta name="description" content="noindex tips">');
    $out->child(qw( 2026 q&a.html ))->spew_utf8('<html></html>');
    # Raw UTF-8 bytes for \x{e9}, as a built page name would be on disk.
    $out->child( 2026, "caf\xc3\xa9 #1 +50%?.html" )->spew_utf8('<html></html>');
    $out->child('hidden.html')->spew_utf8('<meta content="noindex, nofollow" name="robots">');
    $out->child('atom.xml')->spew_utf8('<feed/>');

    is system( $script, "$out" ), 0, 'runs on a build';
    my $xml = Mojo::DOM->new->xml(1)->parse( $out->child('sitemap.xml')->slurp_utf8 );
    is $xml->at('urlset')->attr('xmlns'), 'http://www.sitemaps.org/schemas/sitemap/0.9',
        'root element is a sitemaps.org 0.9 urlset';
    is_deeply [ $xml->find('url')->map( sub { $_->children->map('tag')->join(',') . '' } )->each ],
        [ ('loc') x $xml->find('url')->size ], 'each url has exactly one loc';
    is_deeply [ $xml->find('url > loc')->map('text')->each ],
        [ qw( https://perladvent.org/ https://perladvent.org/2026/
              https://perladvent.org/2026/2026-12-01.html
              https://perladvent.org/2026/2026-12-02.html
              https://perladvent.org/2026/2026-12-03.html
              https://perladvent.org/2026/caf%C3%A9%20%231%20+50%25%3F.html
              https://perladvent.org/2026/q&a.html ) ],
        'lists indexable pages only, sorted, percent-encoded, without index.html';
    like $out->child('sitemap.xml')->slurp_utf8, qr{>https://perladvent\.org/2026/q&amp;a\.html<},
        'escapes XML special characters in a loc';

    isnt system("$script >/dev/null 2>&1"), 0, 'refuses a missing argument';
};

subtest 'coming-soon feed' => sub {
    like slurp( 'script', 'build-site.sh' ),
        qr{^\s*\.\./script/coming-soon-feed\.sh "\$year" "\$target"$}m,
        'build-site.sh swaps in the static feed';
    like slurp( 'script', 'uat-preview.sh' ),
        qr{^script/coming-soon-feed\.sh "\$YEAR" "\$OUT"$}m,
        'uat-preview.sh swaps in the static feed';
    like slurp( 'script', 'uat-preview.sh' ), qr{^script/root-feed\.sh out$}m,
        'uat-preview.sh publishes the root feed';

    my %ini = slurp( '2026', 'advent.ini' ) =~ /^(\w+)\s*=\s*(.*?)\s*$/mg;
    my $script = $root->child( 'script', 'coming-soon-feed.sh' );
    my $tmp    = Path::Tiny->tempdir;
    my $out    = $tmp->child(2026)->mkdir;
    my $feed   = $out->child('atom.xml');

    # What advcal writes before its start_date, trimmed to the parts that matter.
    my $patience = <<"XML";
<feed xmlns="http://www.w3.org/2005/Atom"><id>$ini{uri}</id>
<entry><title>$ini{title} is Coming</title>
<summary>The first door opens in 47 days...</summary></entry></feed>
XML
    $feed->spew_utf8($patience);
    is system( $script, 2026, "$out" ), 0, 'runs on a pre-season build';
    my $xml = $feed->slurp_utf8;
    unlike $xml, qr{@}, 'fills every placeholder';

    my $atom = Mojo::DOM->new->xml(1)->parse($xml);
    is $atom->at('feed > id')->text, $ini{uri}, 'keeps advcal\'s feed id';
    is $atom->at('feed > link[rel=self]')->attr('href'), "$ini{uri}atom.xml",
        'keeps advcal\'s self link';
    is $atom->at('feed > title')->text, $ini{title}, 'keeps advcal\'s feed title';
    is $atom->at('feed > author > name')->text, $ini{editor}, 'keeps advcal\'s feed author';
    is $atom->find('entry')->size, 1, 'has a single entry';
    is $atom->at('entry > title')->text,
        'Year 27 of The Perl Advent Calendar opens on December 1st', 'counts the year from 2000';
    unlike $atom->all_text, qr{\b\d+ days?\b}, 'has no countdown that would change between builds';
    ok !$out->child('atom.xml.tmp')->exists, 'leaves no temp file behind';

    is system( $root->child( 'script', 'root-feed.sh' ), "$tmp" ), 0,
        'root-feed.sh runs on the coming-soon feed';
    $atom = Mojo::DOM->new->xml(1)->parse( $tmp->child('atom.xml')->slurp_utf8 );
    is $atom->at('feed')->attr('xml:base'), $ini{uri}, 'which gets the year as xml:base';
    is $atom->at('feed > id')->text, 'https://perladvent.org/', 'and the stable id';
    is $atom->at('feed > link[rel=self]')->attr('href'), 'https://perladvent.org/atom.xml',
        'and the root self link';

    my $open = <<"XML";
<feed xmlns="http://www.w3.org/2005/Atom"><id>$ini{uri}</id>
<entry><title>Day one</title><summary>An article</summary></entry></feed>
XML
    $feed->spew_utf8($open);
    is system( $script, 2026, "$out" ), 0, 'runs on an open calendar';
    is $feed->slurp_utf8, $open, 'leaves advcal\'s feed alone once the calendar opens';

    isnt system( "$script 2026 >/dev/null 2>&1" ), 0, 'refuses a missing output dir';
    isnt system( "$script 26 $out >/dev/null 2>&1" ), 0, 'refuses a malformed year';
};

# advcal parses every file in a calendar's article_dir as an article, so
# anything else there (a .gitkeep, an editor swap file) breaks the build from
# December 1.
subtest 'article dirs hold only articles' => sub {
    for my $dir ( grep { $_->basename =~ /\A\d{4}\z/ } $root->children ) {
        my $articles = $dir->child('articles');
        next unless $articles->is_dir;
        my @stray = grep { $_->basename !~ /\A\d{4}-\d\d-\d\d\.pod\z/ } $articles->children;
        is_deeply [ map { $_->relative($root)->stringify } @stray ], [],
            "$articles holds only YYYY-MM-DD.pod files";
    }
};

done_testing;
