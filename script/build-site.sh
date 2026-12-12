#!/bin/bash

# Usage ./script/build-site.sh
#
# To build just a single year
# ./script/build-site.sh --single-year 2026
#
# To build the entire month for the current year
# ./script/build-site.sh --single-year 2026 --today 2026-12-31
#
# Watch the filesystem:
# find 2026/articles | entr ./script/build-site.sh --single-year 2026 --today 2026-12-25

pwd
set -eu -o pipefail
# shellcheck source=script/use-forks.sh
source "$(dirname "${BASH_SOURCE[0]}")/use-forks.sh"

ADVCAL_BIN="${ADVCAL_BIN:-advcal}"

if ! command -v "$ADVCAL_BIN" >/dev/null 2>&1; then
    echo "Error: '$ADVCAL_BIN' command not found in PATH."
    echo "Install WWW::AdventCalendar CLI or set ADVCAL_BIN to the advcal executable."
    exit 1
fi

advcal_https_args=()
if "$ADVCAL_BIN" --help 2>&1 | grep -q -- '--https'; then
    advcal_https_args+=(--https)
fi

while [[ $# -gt 0 ]]; do
    key="$1"
    case $key in
    -s | --single-year)
        single_year="$2"
        shift
        shift
        ;;
    -t | --today)
        today="$2"
        shift
        shift
        ;;
    *)
        echo "Unknown option: $key"
        exit 1
        ;;
    esac
done

static_build=out
# Clean output directory (delete contents, not the directory itself for Docker volume mounts)
if [ -d "$static_build" ]; then
    rm -rf ${static_build:?}/*
else
    mkdir $static_build
fi

perl mkarchives $static_build

for year in $(seq 2000 2010); do
    if [[ "${single_year:-}" && $single_year -ne $year ]]; then
        continue
    fi
    echo "copying $year"
    cp -R "$year" out/
done

for year in 1999 $(seq 2011 2026); do
    if [[ ${single_year:-} && $single_year -ne $year ]]; then
        continue
    fi
    target="$static_build/$year"
    mkdir -p "$target"
    cd "$year"

    # advcal reads articles/ from December 1 on, but git cannot track it empty
    # (and a placeholder file there would be read as an article), so a year
    # gets it only with its first published article.
    mkdir -p articles

    asset_dir="share/static"
    mkdir -p "$asset_dir"
    mkdir -p "../$target/$asset_dir"

    if [[ $(ls "$asset_dir/" | wc -l) -gt 0 ]]; then
        cp -R "$asset_dir/"* "../$target/"
    fi

    if [[ ${today:-} ]]; then
        "$ADVCAL_BIN" -c advent.ini -o "../$target" "${advcal_https_args[@]}" --today "$today"
    else
        "$ADVCAL_BIN" -c advent.ini -o "../$target" "${advcal_https_args[@]}"
    fi
    # Until December 1, a static feed replaces advcal's ever-changing one.
    ../script/coming-soon-feed.sh "$year" "$target"

    if [[ -e "$year.css" ]]; then
        cp "$year.css" "../$static_build/$year"
    fi
    cd ..
done

for year in $(seq 2000 2026); do
    if test -d "out/$year"; then
        cp favicon.ico "out/$year/"
    fi
done

# Root pages, including 404.html (GitHub Pages serves it for unknown paths).
cp ./*.html out/
script/root-feed.sh out
# Custom domain for GitHub Pages, so it survives a Pages settings reset.
cp CNAME out/
cp -R images out/
cp favicon.ico out/

Markdown.pl contact.mkdn >out/contact.html
Markdown.pl FAQ.mkdn >out/FAQ.html
Markdown.pl FAQ-submit.mkdn >out/FAQ-submit.html
