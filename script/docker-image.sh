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
#   TAG=latest script/docker-image.sh    # take the newest image instead
#
# The image is amd64 only (see x-platform in docker-compose.yml), so the pull
# names the platform; without it an arm64 host finds no matching manifest.

set -euo pipefail
cd "$(dirname "$0")/.."

pull_only=""
[[ "${1:-}" == --pull-only ]] && pull_only=1

image="ghcr.io/perladvent/perl-advent:${TAG:-$(script/ci/docker-deps-tag.sh)}"

if docker pull --platform linux/amd64 "$image"; then
    docker tag "$image" perl-advent:latest
    exit 0
fi

echo "No published image $image" >&2
[[ -z "$pull_only" ]] || exit 1
echo "Building perl-advent:latest locally instead" >&2
exec docker compose build perl-advent
