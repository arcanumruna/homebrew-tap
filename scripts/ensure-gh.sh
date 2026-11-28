#!/bin/bash
# Make sure `gh` is available: ensure-gh.sh <bin-dir>
# Does nothing when gh is on PATH. Otherwise installs the pinned linux amd64 release into <bin-dir> (sha256 checked);
# the caller puts <bin-dir> on PATH. ENSURE_GH_BASE and ENSURE_GH_PLATFORM override the download base and the
# platform string (tests only). Exit 0 on success; 1 on a refusal, with one stderr line "ensure-gh: <reason>".
set -euo pipefail

GH_VERSION=2.106.0
GH_SHA256=a476449fa9625413c54a3734eded62e9e480e49f421ff08e7f3b3879c059a033
GH_DOWNLOAD_BASE=${ENSURE_GH_BASE:-https://github.com/cli/cli/releases/download}

die() {
  echo "ensure-gh: $1" >&2
  exit 1
}

[ $# -eq 1 ] || die "usage: ensure-gh.sh <bin-dir>"
bin=$1
command -v gh >/dev/null 2>&1 && exit 0
[ "${ENSURE_GH_PLATFORM:-$(uname -s)-$(uname -m)}" = Linux-x86_64 ] || die "gh is missing and can only be installed on linux amd64"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tarball=gh_${GH_VERSION}_linux_amd64.tar.gz
url=$GH_DOWNLOAD_BASE/v$GH_VERSION/$tarball
if command -v curl >/dev/null 2>&1; then
  curl -fsSL -o "$tmp/$tarball" "$url" || die "cannot download gh $GH_VERSION"
elif command -v wget >/dev/null 2>&1; then
  wget -q -O "$tmp/$tarball" "$url" || die "cannot download gh $GH_VERSION"
else
  die "gh is missing and neither curl nor wget is available"
fi
printf '%s  %s\n' "$GH_SHA256" "$tarball" >"$tmp/gh.sha256"
(cd "$tmp" && sha256sum -c gh.sha256 >/dev/null 2>&1) || die "gh $GH_VERSION checksum mismatch"
tar -xzf "$tmp/$tarball" -C "$tmp"
mkdir -p "$bin"
cp "$tmp/gh_${GH_VERSION}_linux_amd64/bin/gh" "$bin/gh"
