#!/usr/bin/env bash
# Print the GHCR tag for the image that matches HEAD's build inputs: the
# Dockerfile, .dockerignore, the cpanfile and the inc/ submodule commits. The
# publish workflow pushes this tag and CI pulls it, so a change to any of
# those inputs misses the published image and CI builds its own instead.
set -euo pipefail

echo "deps-$(git ls-tree -r HEAD .dockerignore Dockerfile cpanfile inc | sha256sum | cut -c1-16)"
