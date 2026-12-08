#!/usr/bin/env bash
#
# Make perl-advent:latest, the image docker-compose.yml runs, available.
# Pulls the image published to GHCR for HEAD's build inputs (see
# script/ci/docker-deps-tag.sh) and tags it; builds it with Compose when no
# such image exists, e.g. on a branch that changes the Dockerfile or cpanfile.
#
# Usage:
#   script/docker-image.sh               # pull, else build
#   script/docker-image.sh --pull-only   # pull, else exit 1 (CI builds itself)
#   PERL_ADVENT_IMAGE_TAG=latest script/docker-image.sh  # the newest image
#
# --pull-only ignores PERL_ADVENT_IMAGE_TAG, so CI always runs the image for
# its own build inputs.
#
# The image is amd64 only (see x-platform in docker-compose.yml), so the pull
# names the platform; without it an arm64 host finds no matching manifest.

set -euo pipefail
cd "$(dirname "$0")/.."

pull_only=""
case "${1:-}" in
    "") ;;
    --pull-only) pull_only=1 ;;
    *) echo "usage: $0 [--pull-only]" >&2; exit 2 ;;
esac

tag="${PERL_ADVENT_IMAGE_TAG:-}"
[[ -z "$pull_only" ]] || tag=""
tag="${tag:-$(script/ci/docker-deps-tag.sh)}"
if [[ ! "$tag" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]]; then
    echo "error: not an image tag: $tag" >&2
    exit 2
fi
image="ghcr.io/perladvent/perl-advent:$tag"

# Keep the pull's progress on stdout; capture its error to tell a missing
# image from a network or daemon failure.
if { err="$(docker pull --platform linux/amd64 "$image" 2>&1 1>&3)"; } 3>&1; then
    [[ -z "$err" ]] || echo "$err" >&2
    docker tag "$image" perl-advent:latest
    exit 0
fi
echo "$err" >&2
# A missing tag reads "...: not found" (Docker 29) or "manifest unknown".
if ! grep -qiE 'manifest unknown|: not found$' <<<"$err"; then
    echo "error: could not pull $image (offline? Docker not running?)" >&2
    exit 1
fi

echo "No published image $image" >&2
[[ -z "$pull_only" ]] || exit 1
echo "Building perl-advent:latest locally instead" >&2
exec docker compose build perl-advent
