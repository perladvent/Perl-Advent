#!/bin/bash
#
# Container side of `make preview-docker`: build the site, render the article,
# then serve out/ and re-render whenever a file beside the article (or in the
# static/ subdirectory preview-article.sh also reads images from) changes.
# The container runs as root, so after every render, even a failed one, files
# it wrote go back to HOST_UID_GID; root-owned files would break a later host
# `make site`.
#
# The checkout is bind-mounted, so this polls it rather than using Compose
# Watch, which ignores bind-mounted paths. Polling also catches saves on Docker
# VMs (Colima, Docker Desktop) that don't forward inotify events.
#
# On SIGTERM (Ctrl-C on `docker compose up`) or SIGINT it lets a running build
# or render finish, so the render's cleanup removes what it staged, then stops
# with the status for the last signal: 143 for TERM, 130 for INT.
# tini signals only this process, so the build and render never see it.
#
# Usage (env: ARTICLE, HOST_UID_GID, PORT):
#   script/docker-preview.sh

set -euo pipefail
cd "$(dirname "$0")/.."

# Fail before the slow site build, not after it.
[[ -f "${ARTICLE:-}" ]] || { echo "error: no such file: ${ARTICLE:-}" >&2; exit 1; }

give_back() {
    [[ -n "${HOST_UID_GID:-}" ]] || return 0
    chown -R -- "$HOST_UID_GID" out || echo "warning: could not chown out/" >&2
    # What a build or render leaves in 2026/, e.g. articles/. Hard-linked
    # files are skipped: their other names may be outside the checkout.
    [[ -d 2026 ]] || return 0
    find 2026 -xdev -user 0 ! \( -type f -links +1 \) \
        -exec chown -h -- "$HOST_UID_GID" {} + \
        || echo "warning: could not chown files written as root in 2026/" >&2
}

# Changes when any file the render reads from does. Never fails, so a file
# vanishing mid-poll (an editor's rename-on-save) can't end the watcher.
snapshot() {
    local dir
    dir="$(dirname "$ARTICLE")"
    perl -MTime::HiRes=stat -e '
        for my $dir (@ARGV) {
            opendir my $dh, $dir or next;
            for my $name (sort readdir $dh) {
                my $path = "$dir/$name";
                my @st = stat $path or next;
                print "$st[9] $st[7] $path\n" if -f $path;
            }
        }' "$dir" "$dir/static" || true
}

watch_article() {
    local last="$1" now stop=""
    trap 'stop=1' TERM
    while sleep 1 && [[ -z "$stop" ]]; do
        now="$(snapshot)"
        [[ "$now" != "$last" ]] || continue
        last="$now"
        echo "Change detected; re-rendering $ARTICLE"
        bash script/preview-article.sh "$ARTICLE" \
            || echo "Render failed; fix the article and save again" >&2
        give_back
    done
}

# Taken before the build, so a save during the first render still re-renders.
first="$(snapshot)"

# Holds the exit status for the signal that asked to stop.
stopping=""
trap 'stopping=143' TERM
trap 'stopping=130' INT

rc=0
# The preview only renders 2026, so skip the other years (slow under emulation).
bash script/build-site.sh --single-year 2026 || rc=$?
[[ $rc -ne 0 ]] || bash script/preview-article.sh "$ARTICLE" || rc=$?
give_back
[[ $rc -eq 0 ]] || exit "$rc"
[[ -z "$stopping" ]] || exit "$stopping"

watch_article "$first" &
watcher=$!
http_this out --host 0.0.0.0 --port "$PORT" --autoindex &
server=$!

trap 'stopping=143; kill -TERM "$server" 2>/dev/null || true' TERM
trap 'stopping=130; kill -TERM "$server" 2>/dev/null || true' INT
# A signal that came while the jobs started only set $stopping.
[[ -z "$stopping" ]] || kill -TERM "$server" 2>/dev/null || true
wait "$server" || rc=$?
wait "$server" 2>/dev/null || true
kill -TERM "$watcher" 2>/dev/null || true
wait "$watcher" || true
# Stopped by a signal: exit for it, not with the server's status.
exit "${stopping:-$rc}"
