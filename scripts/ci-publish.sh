#!/bin/bash
# Publish a CLI release to the tap from CI.
#
#   ci-publish.sh <arcanum|rune> <version> <dist-dir>
#
# Run it from a fresh, unauthenticated clone of the tap (the caller clones the public repo over https).
# Environment: GH_TOKEN, the tap token (contents write on arcanumruna/homebrew-tap). Required, never printed,
# never put in argv, a remote URL or a file: gh reads it from the environment, git gets it through the
# GIT_CONFIG_* http.extraHeader env.
# Exit 0 on success; 1 on a refusal, with one stderr line "ci-publish: <reason>".
set -euo pipefail

GH_VERSION=2.106.0
GH_SHA256=a476449fa9625413c54a3734eded62e9e480e49f421ff08e7f3b3879c059a033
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

# gh: use the one on PATH, else a pinned linux/amd64 release tarball, checked, in a temp dir.
if ! command -v gh >/dev/null 2>&1; then
  [ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || die "gh is missing and can only be installed on linux amd64"
  tarball=gh_${GH_VERSION}_linux_amd64.tar.gz
  curl -fsSL -o "$TMP/$tarball" "https://github.com/cli/cli/releases/download/v$GH_VERSION/$tarball" ||
    die "cannot download gh $GH_VERSION"
  printf '%s  %s\n' "$GH_SHA256" "$tarball" >"$TMP/gh.sha256"
  (cd "$TMP" && sha256sum -c gh.sha256 >/dev/null 2>&1) || die "gh $GH_VERSION checksum mismatch"
  tar -xzf "$TMP/$tarball" -C "$TMP"
  mkdir -p "$TMP/bin"
  cp "$TMP/gh_${GH_VERSION}_linux_amd64/bin/gh" "$TMP/bin/gh"
  PATH="$TMP/bin:$PATH"
fi

# Identity of the token's user (the tap refuses anything but a users.noreply.github.com address).
who=$(gh api user --jq '.login + " " + (.id | tostring)') || die "cannot read the token's user"
login=${who% *}
id=${who##* }
[ -n "$login" ] && [ -n "$id" ] && [ "$login" != "$who" ] || die "unexpected answer from gh api user"
export GIT_AUTHOR_NAME=$login GIT_COMMITTER_NAME=$login
export GIT_AUTHOR_EMAIL="$id+$login@users.noreply.github.com" GIT_COMMITTER_EMAIL="$id+$login@users.noreply.github.com"

# Push/fetch credentials through env only.
auth=$(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.extraHeader GIT_CONFIG_VALUE_0="Authorization: Basic $auth"
unset auth

git -C "$repo" remote set-url origin "$TAP_URL"

export PUBLISH_REPO_DIR=$repo
export PUBLISH_TRAILER=
bash "$here/publish.sh" publish "$cli" "$ver" "$dist"
