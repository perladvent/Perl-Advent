#!/bin/bash
#
# Publish the newest calendar's feed at the site root, as /atom.xml and as
# /RSS.xml (for subscribers of the old root feed), so readers have one feed URL
# that outlives the year.
#
# The newest built year is the current calendar from February to December, and
# still last year's in January until prepare-new-year.sh adds the new year.
#
# Three rewrites, all at feed level: the self link points at the root feed; the
# id is the site root, as a feed id must not change when the year does; and
# xml:base is the year's URL, so relative image URLs in summaries still resolve.
#
# Usage: script/root-feed.sh OUTPUT_DIR
#   Run it after every year has been built into OUTPUT_DIR/YEAR. A build
#   without any year feed (e.g. a single year from 2000-2010) is left alone.

set -eu -o pipefail

if [[ $# -ne 1 ]]; then
    echo "usage: $0 OUTPUT_DIR" >&2
    exit 2
fi
out="$1"
# The perl rewrite can die after the redirect created the temp file.
trap 'rm -f "$out/atom.xml.tmp"' EXIT

shopt -s nullglob
feeds=("$out"/[0-9][0-9][0-9][0-9]/atom.xml)
if [[ ${#feeds[@]} -eq 0 ]]; then
    exit 0
fi
# Globs expand sorted, so the last match is the newest year.
newest="${feeds[${#feeds[@]}-1]}"
year="$(basename "$(dirname "$newest")")"

# Entry summaries are entity-escaped, so the first raw <feed>, <id> and
# <link rel="self"> are the feed's own; entries follow them. A rewrite that
# matches nothing means advcal's feed changed shape, so fail the build.
YEAR="$year" perl -0777 -pe '
    s{<feed\b}{<feed xml:base="https://perladvent.org/$ENV{YEAR}/"}
        or die "root-feed.sh: no <feed> in $ARGV\n";
    s{<id>[^<]*</id>}{<id>https://perladvent.org/</id>}
        or die "root-feed.sh: no <id> in $ARGV\n";
    s{<link\b[^>]*\brel="self"[^>]*>}{
        (my $link = $&) =~ s{\bhref="[^"]*"}{href="https://perladvent.org/atom.xml"};
        $link
    }e or die "root-feed.sh: no self link in $ARGV\n";
' "$newest" >"$out/atom.xml.tmp"
cp "$out/atom.xml.tmp" "$out/RSS.xml"
mv "$out/atom.xml.tmp" "$out/atom.xml"
echo "wrote $newest to $out/atom.xml and $out/RSS.xml"
