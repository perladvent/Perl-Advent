#!/usr/bin/env perl
#
# Write OUTPUT_DIR/sitemap.xml listing every indexable page in the build.
#
# Usage: script/sitemap.pl OUTPUT_DIR
#   Run it last, after every page has been written into OUTPUT_DIR.

use v5.36;
use File::Find qw( find );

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

            # Redirects (2000-2010 stubs; index.html in Dec/Jan via splash-screen.sh) and noindex pages.
            return if $html =~ /<meta\s+http-equiv="refresh"/i;
            return if $html =~ /<meta\s+name="robots"\s+content="noindex"/i;

            ( my $path = substr $_, length($out) + 1 ) =~ s{(?:\A|(?<=/))index\.html\z}{};
            push @urls, "https://perladvent.org/$path";
        },
    },
    $out
);

open my $fh, '>', "$out/sitemap.xml" or die "$out/sitemap.xml: $!\n";
print $fh qq{<?xml version="1.0" encoding="UTF-8"?>\n},
    qq{<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n},
    ( map {"<url><loc>$_</loc></url>\n"} sort @urls ),
    "</urlset>\n";
close $fh or die "$out/sitemap.xml: $!\n";
say 'wrote ' . @urls . " URLs to $out/sitemap.xml";
