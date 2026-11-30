#!/bin/bash
# Publish a CLI release to the tap from CI.
#
#   ci-publish.sh <arcanum|rune> <version> <dist-dir>
#
# Run it from a fresh, unauthenticated clone of the tap (the caller clones the public repo over https).
# Environment: GH_TOKEN, the tap token (contents write on arcanumruna/homebrew-tap). Required, never printed,
# never put in argv, a remote URL or a file: gh reads it from the environment, git gets it through the
# GIT_CONFIG_* http.extraHeader env.
# PUBLISH_NOTES_FILE (optional): absolute path of the release notes (markdown); unset gives "<cli> <version>".
# Exit 0 on success; 1 on a refusal, with one stderr line "ci-publish: <reason>".
set -euo pipefail
# Tracing off: under `bash -x` the token would be printed by the first command that expands it.
{ set +x; } 2>/dev/null

TAP_URL=https://github.com/arcanumruna/homebrew-tap.git

die() {
  echo "ci-publish: $1" >&2
  exit 1
}

[ $# -eq 3 ] || die "usage: ci-publish.sh <arcanum|rune> <version> <dist-dir>"
cli=$1 ver=$2 dist=$3
[ -n "${GH_TOKEN:-}" ] || die "GH_TOKEN is not set"

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
dist=$(cd "$dist" 2>/dev/null && pwd) || die "dist dir not found"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# gh: the one on PATH, else the pinned release (see ensure-gh.sh).
bash "$here/ensure-gh.sh" "$TMP/bin" || exit 1
PATH="$TMP/bin:$PATH"

# Identity of the token's user (the tap refuses anything but a users.noreply.github.com address).
who=$(gh api user --jq '.login + " " + (.id | tostring)') || die "cannot read the token's user"
login=${who% *}
id=${who##* }
[ -n "$login" ] && [ -n "$id" ] && [ "$login" != "$who" ] || die "unexpected answer from gh api user"
export GIT_AUTHOR_NAME=$login GIT_COMMITTER_NAME=$login
export GIT_AUTHOR_EMAIL="$id+$login@users.noreply.github.com" GIT_COMMITTER_EMAIL="$id+$login@users.noreply.github.com"

# Push/fetch credentials through env only.
# Scoped to github.com so no other remote a child git process contacts gets the header.
auth=$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraHeader GIT_CONFIG_VALUE_0="Authorization: Basic $auth"
unset auth

git -C "$repo" remote set-url origin "$TAP_URL"

export PUBLISH_REPO_DIR=$repo
export PUBLISH_TRAILER=
bash "$here/publish.sh" publish "$cli" "$ver" "$dist"
