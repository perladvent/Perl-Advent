#!/bin/bash
#
# Container side of `make preview-docker`: build the site, render the article,
# then serve out/ and re-render whenever a file beside the article changes.
# out/ goes back to HOST_UID_GID after every render, even a failed one, since
# the container runs as root and root-owned output would break a later host
# `make site`.
#
# The checkout is bind-mounted, so this polls it rather than using Compose
# Watch, which ignores bind-mounted paths. Polling also catches saves on Docker
# VMs (Colima, Docker Desktop) that don't forward inotify events.
#
# Usage (env: ARTICLE, HOST_UID_GID, PORT):
#   script/docker-preview.sh

set -euo pipefail
cd "$(dirname "$0")/.."

# Fail before the slow site build, not after it.
[[ -f "${ARTICLE:-}" ]] || { echo "error: no such file: ${ARTICLE:-}" >&2; exit 1; }

give_back_out() {
    if [[ -n "${HOST_UID_GID:-}" ]]; then
        chown -R -- "$HOST_UID_GID" out || echo "warning: could not chown out/" >&2
    fi
}

# Changes when any file in the article's directory (e.g. an image) does.
snapshot() {
    find "$(dirname "$ARTICLE")" -maxdepth 1 -type f -printf '%T@ %s %p\n' | sort
}

watch_article() {
    local last now
    last="$(snapshot)"
    while sleep 1; do
        now="$(snapshot)"
        [[ "$now" != "$last" ]] || continue
        last="$now"
        echo "Change detected; re-rendering $ARTICLE"
        bash script/preview-article.sh "$ARTICLE" \
            || echo "Render failed; fix the article and save again" >&2
        give_back_out
    done
}

rc=0
# The preview only renders 2026, so skip the other years (slow under emulation).
bash script/build-site.sh --single-year 2026 || rc=$?
[[ $rc -ne 0 ]] || bash script/preview-article.sh "$ARTICLE" || rc=$?
give_back_out
[[ $rc -eq 0 ]] || exit "$rc"

watch_article &
exec http_this out --host 0.0.0.0 --port "$PORT" --autoindex
