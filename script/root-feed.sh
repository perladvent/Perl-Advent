#!/bin/bash
#
# Publish the newest calendar's feed at the site root, as /atom.xml and as
# /RSS.xml (for subscribers of the old root feed), so readers have one feed URL
# that outlives the year.
#
# The newest built year is the current calendar from February to December, and
# still last year's in January until prepare-new-year.sh adds the new year.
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

shopt -s nullglob
feeds=("$out"/[0-9][0-9][0-9][0-9]/atom.xml)
if [[ ${#feeds[@]} -eq 0 ]]; then
    exit 0
fi
# Globs expand sorted, so the last match is the newest year.
newest="${feeds[-1]}"

# Only the feed's own self link moves; entry summaries are entity-escaped, so
# the first raw <link rel="self"> is the feed's.
perl -0777 -pe '
    s{<link\b[^>]*\brel="self"[^>]*>}{
        (my $link = $&) =~ s{\bhref="[^"]*"}{href="https://perladvent.org/atom.xml"};
        $link
    }e
' "$newest" >"$out/atom.xml.tmp"
cp "$out/atom.xml.tmp" "$out/RSS.xml"
mv "$out/atom.xml.tmp" "$out/atom.xml"
echo "wrote $newest to $out/atom.xml and $out/RSS.xml"
