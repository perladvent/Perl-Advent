#!/usr/bin/env perl
#
# Write OUTPUT_DIR/sitemap.xml listing every .html page in OUTPUT_DIR except
# redirect stubs (the 2000-2010 padding redirects, and in-season.html, which
# splash-screen.sh copies over index.html in Dec/Jan so / drops out then) and
# noindex pages (404.html).
#
# Usage: script/sitemap.pl OUTPUT_DIR
#   Run it last, after every page has been written into OUTPUT_DIR.

use v5.36;
use File::Find qw( find );
use URI::Escape qw( uri_escape );
use XML::Writer ();

if ( @ARGV != 1 ) {
    print STDERR "usage: $0 OUTPUT_DIR\n";
    exit 2;
}
my $out = shift;

my @urls;
find(
    {
        no_chdir => 1,
        wanted   => sub {
            return unless /\.html\z/ && -f;
            open my $fh, '<:raw', $_ or die "$_: $!\n";
            my $html = do { local $/; <$fh> };
            return if $html =~ /<meta\b[^>]*\bhttp-equiv\s*=\s*["']?refresh/i;
            return if $html =~ /<meta\b(?=[^>]*\bname\s*=\s*["']?robots\b)[^>]*\bnoindex/i;

            ( my $path = substr $_, length($out) + 1 ) =~ s{(?:\A|(?<=/))index\.html\z}{};
            # Percent-encode all but RFC 3986 path characters; & stays for XML::Writer.
            push @urls, "https://perladvent.org/" . uri_escape( $path, q{^A-Za-z0-9\-._~!$&'()*+,;=:@/} );
        },
    },
    $out
);

open my $fh, ">", "$out/sitemap.xml" or die "$out/sitemap.xml: $!\n";
my $xml = XML::Writer->new( OUTPUT => $fh, DATA_MODE => 1, DATA_INDENT => 2 );
$xml->xmlDecl("UTF-8");
$xml->startTag( "urlset", xmlns => "http://www.sitemaps.org/schemas/sitemap/0.9" );
for my $url ( sort @urls ) {
    $xml->startTag("url");
    $xml->dataElement( loc => $url );
    $xml->endTag("url");
}
$xml->endTag("urlset");
$xml->end;
close $fh or die "$out/sitemap.xml: $!\n";
say 'wrote ' . @urls . " URLs to $out/sitemap.xml";
