#!/bin/bash
# Publish a CLI release to this tap and regenerate its formula (and Scoop manifest).
#
#   publish.sh render formula <arcanum|rune> <version> <SHA256SUMS>
#   publish.sh render scoop <arcanum|rune> <version> <SHA256SUMS>
#   publish.sh render allowlist rune <version> <SHA256SUMS>
#   publish.sh publish  <arcanum|rune> <version> <dist-dir>
#   publish.sh rerender <arcanum|rune> <version> <dist-dir>
#
# Exit 0 on success; 1 on a refusal, with exactly one stderr line "publish: <reason>".
# bash 3.2 compatible (macOS).
set -euo pipefail

GH=${PUBLISH_GH:-gh}
GIT=${PUBLISH_GIT:-git}
REPO_DIR=${PUBLISH_REPO_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
TAP=arcanumruna/homebrew-tap
HOMEPAGE=https://github.com/$TAP
# PUBLISH_NOTES_FILE: the release notes (markdown) for publish; unset writes just "<cli> <version>".
NOTES_FILE=${PUBLISH_NOTES_FILE:-}
# PUBLISH_TRAILER: unset keeps this default; set but empty writes no trailer; else that line.
TRAILER=${PUBLISH_TRAILER-"Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"}
ALLOWLIST_PATH=audit_exceptions/mismatched_binary_allowlist.json

die() {
  echo "publish: $1" >&2
  exit 1
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# ---------------------------------------------------------------- validation

check_cli() {
  case $1 in
    arcanum | rune) ;;
    *) die "unknown cli $1" ;;
  esac
}

check_version() {
  [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must be x.y.z"
}

# sha_of <sums> <asset>: the hash listed for an asset, empty when absent.
sha_of() {
  awk -v n="$2" '$2 == n { print $1; exit }' "$1"
}

need_asset() {
  [ -n "$(sha_of "$1" "$2")" ] || die "missing $2"
}

# require_assets <cli> <version> <sums>
require_assets() {
  local cli=$1 ver=$2 sums=$3 p
  [ -f "$sums" ] || die "missing SHA256SUMS"
  case $cli in
    arcanum)
      for p in darwin-amd64 darwin-arm64 linux-amd64 linux-arm64; do
        need_asset "$sums" "$cli-$ver-$p.tar.gz"
      done
      need_asset "$sums" "$cli-$ver-windows-amd64.zip"
      ;;
    rune)
      for p in darwin-amd64 linux-amd64 linux-arm64; do
        need_asset "$sums" "$cli-$ver-$p.tar.gz"
      done
      need_asset "$sums" "$cli-$ver-windows-amd64.zip"
      ;;
  esac
}

# ---------------------------------------------------------------- rendering

render_formula() {
  local cli=$1 ver=$2 sums=$3
  local base="$HOMEPAGE/releases/download/$cli-v$ver"
  local da dm la lm desc cls
  da=$(sha_of "$sums" "$cli-$ver-darwin-arm64.tar.gz")
  dm=$(sha_of "$sums" "$cli-$ver-darwin-amd64.tar.gz")
  la=$(sha_of "$sums" "$cli-$ver-linux-arm64.tar.gz")
  lm=$(sha_of "$sums" "$cli-$ver-linux-amd64.tar.gz")
  case $cli in
    arcanum)
      cls=Arcanum
      desc="Platform CLI for Arcanum: auth, projects, config and services"
      ;;
    rune)
      cls=Rune
      desc="Command-line client for Rune: QL console, schemas, catalog and security"
      ;;
  esac

  cat <<EOF
class $cls < Formula
  desc "$desc"
  homepage "$HOMEPAGE"
  version "$ver"
EOF
  if [ "$cli" = rune ]; then
    echo '  license :cannot_represent'
  fi
  echo
  if [ -n "$da" ]; then
    cat <<EOF
  on_macos do
    on_arm do
      url "$base/$cli-$ver-darwin-arm64.tar.gz"
      sha256 "$da"
    end
    on_intel do
      url "$base/$cli-$ver-darwin-amd64.tar.gz"
      sha256 "$dm"
    end
  end
EOF
  else
    cat <<EOF
  on_macos do
    on_arm do
      url "$base/$cli-$ver-darwin-amd64.tar.gz"
      sha256 "$dm"
    end
    on_intel do
      url "$base/$cli-$ver-darwin-amd64.tar.gz"
      sha256 "$dm"
    end
  end
EOF
  fi
  cat <<EOF

  on_linux do
    on_arm do
      url "$base/$cli-$ver-linux-arm64.tar.gz"
      sha256 "$la"
    end
    on_intel do
      url "$base/$cli-$ver-linux-amd64.tar.gz"
      sha256 "$lm"
    end
  end

EOF
  if [ "$cli" = rune ]; then
    cat <<EOF
  conflicts_with "rune", because: "both install a \`rune\` binary"

EOF
  fi
  cat <<EOF
  def install
    bin.install "$cli"
  end
EOF
  if [ "$cli" = rune ] && [ -z "$da" ]; then
    cat <<'EOF'

  def caveats
    on_macos do
      on_arm do
        <<~EOS
          rune is an Intel (x86_64) build. On Apple Silicon it runs under Rosetta 2.
          Install Rosetta once with: softwareupdate --install-rosetta --agree-to-license
        EOS
      end
    end
  end
EOF
  fi
  echo
  if [ "$cli" = arcanum ]; then
    cat <<'EOF'
  test do
    assert_match "arcanum #{version}", shell_output("#{bin}/arcanum --version")
  end
end
EOF
  else
    cat <<'EOF'
  test do
    assert_match "Usage:", shell_output("#{bin}/rune 2>&1", 1)
    refute_match "live mode requires", shell_output("#{bin}/rune schema list --broker 127.0.0.1:1 2>&1", 1)
  end
end
EOF
  fi
}

render_scoop() {
  local cli=$1 ver=$2 sums=$3
  local base="$HOMEPAGE/releases/download/$cli-v$ver"
  local h desc
  case $cli in
    arcanum) desc="Platform CLI for Arcanum: auth, projects, config and services" ;;
    rune) desc="Rune CLI: Rune QL, catalog and namespace tools" ;;
  esac
  h=$(sha_of "$sums" "$cli-$ver-windows-amd64.zip")
  cat <<EOF
{
    "version": "$ver",
    "description": "$desc",
    "homepage": "$HOMEPAGE",
    "architecture": {
        "64bit": {
            "url": "$base/$cli-$ver-windows-amd64.zip",
            "hash": "$h"
        }
    },
    "bin": "$cli.exe"
}
EOF
}

# The allowlist is needed only when the macOS arm64 build is absent: the x86-only
# binary would otherwise fail "brew audit" on Apple Silicon. Shape: a JSON array of
# formula names (Library/Homebrew/tap.rb, Tap#audit_exception, "when Array").
render_allowlist() {
  local cli=$1 ver=$2 sums=$3
  [ "$cli" = rune ] || return 0
  if [ -z "$(sha_of "$sums" "$cli-$ver-darwin-arm64.tar.gz")" ]; then
    echo '["rune"]'
  fi
}

cmd_render() {
  [ $# -eq 5 ] || die "usage: publish.sh render formula|scoop|allowlist <cli> <version> <SHA256SUMS>"
  local kind=$2 cli=$3 ver=$4 sums=$5
  check_cli "$cli"
  check_version "$ver"
  require_assets "$cli" "$ver" "$sums"
  case $kind in
    formula) render_formula "$cli" "$ver" "$sums" ;;
    scoop) render_scoop "$cli" "$ver" "$sums" ;;
    allowlist) render_allowlist "$cli" "$ver" "$sums" ;;
    *) die "unknown render kind $kind" ;;
  esac
}

# render_all <cli> <ver> <sums> <outdir>: the managed files, as outdir/<repo path>.
render_all() {
  local cli=$1 ver=$2 sums=$3 out=$4
  mkdir -p "$out/Formula"
  render_formula "$cli" "$ver" "$sums" >"$out/Formula/$cli.rb"
  mkdir -p "$out/bucket"
  render_scoop "$cli" "$ver" "$sums" >"$out/bucket/$cli.json"
  if [ "$cli" = rune ]; then
    local al
    al=$(render_allowlist "$cli" "$ver" "$sums")
    if [ -n "$al" ]; then
      mkdir -p "$out/audit_exceptions"
      printf '%s\n' "$al" >"$out/$ALLOWLIST_PATH"
    fi
  fi
}

managed_paths() {
  if [ "$1" = arcanum ]; then
    echo "Formula/arcanum.rb bucket/arcanum.json"
  else
    echo "Formula/rune.rb bucket/rune.json $ALLOWLIST_PATH"
  fi
}

# ---------------------------------------------------------------- dist dir

# check_dist <dist-dir> <cli> <ver>
check_dist() {
  local dist=$1 cli=$2 ver=$3 f name
  [ -d "$dist" ] || die "missing $dist"
  [ -f "$dist/SHA256SUMS" ] || die "missing SHA256SUMS"
  for f in "$dist"/*; do
    [ -e "$f" ] || continue
    name=$(basename "$f")
    [ "$name" = SHA256SUMS ] && continue
    awk -v n="$name" '$2 == n { found = 1 } END { exit !found }' "$dist/SHA256SUMS" || die "unlisted file $name"
  done
  for name in $(awk '{ print $2 }' "$dist/SHA256SUMS"); do
    [ -f "$dist/$name" ] || die "missing $name"
  done
  (cd "$dist" && shasum -a 256 -c SHA256SUMS >/dev/null 2>&1) || die "checksum mismatch"
  require_assets "$cli" "$ver" "$dist/SHA256SUMS"
}

# dist_digests <dist-dir>: "<name>\tsha256:<hex>" for every file, sorted.
dist_digests() {
  local f
  for f in "$1"/*; do
    printf '%s\tsha256:%s\n' "$(basename "$f")" "$(shasum -a 256 "$f" | awk '{ print $1 }')"
  done | LC_ALL=C sort
}

# ---------------------------------------------------------------- gh queries

# view_release <tag>: sets REL_STATE to absent|draft|published and REL_JSON.
view_release() {
  local tag=$1 rc=0
  REL_JSON=$("$GH" release view "$tag" --repo "$TAP" --json tagName,isDraft,assets 2>"$TMP/gh.err") || rc=$?
  if [ "$rc" -ne 0 ]; then
    if grep -q 'release not found' "$TMP/gh.err"; then
      REL_STATE=absent
      return 0
    fi
    die "cannot query release $tag"
  fi
  REL_STATE=$(printf '%s' "$REL_JSON" | python3 -I -c '
import json, sys
try:
    d = json.load(sys.stdin)["isDraft"]
    if d is not True and d is not False:
        raise ValueError
    print("draft" if d else "published")
except Exception:
    sys.exit(2)
' 2>/dev/null) || die "cannot query release $tag"
  case $REL_STATE in
    draft | published) ;;
    *) die "cannot query release $tag" ;;
  esac
}

# release_digests <tag>: digests of REL_JSON's assets, like dist_digests. An empty
# or null digest is replaced by the hash of the downloaded asset.
release_digests() {
  local tag=$1 name digest dl
  printf '%s' "$REL_JSON" | python3 -I -c '
import json, sys
for a in json.load(sys.stdin)["assets"]:
    print(a["name"] + "\t" + (a.get("digest") or ""))
' >"$TMP/assets.txt" 2>/dev/null || return 1
  : >"$TMP/remote.unsorted"
  while IFS="$(printf '\t')" read -r name digest; do
    if [ -z "$digest" ]; then
      dl=$(mktemp -d "$TMP/dl.XXXXXX") || return 1
      "$GH" release download "$tag" --repo "$TAP" --pattern "$name" --dir "$dl" >/dev/null 2>"$TMP/dl.err" || return 1
      digest="sha256:$(shasum -a 256 "$dl/$name" | awk '{ print $1 }')"
    fi
    printf '%s\t%s\n' "$name" "$digest" >>"$TMP/remote.unsorted"
  done <"$TMP/assets.txt"
  LC_ALL=C sort "$TMP/remote.unsorted"
}

release_matches_dist() {
  local tag=$1 dist=$2
  release_digests "$tag" >"$TMP/remote.txt" || die "cannot query release $tag"
  dist_digests "$dist" >"$TMP/local.txt"
  cmp -s "$TMP/remote.txt" "$TMP/local.txt"
}

# check_tag_absent <tag>: the tag must not exist (only HTTP 404 is accepted).
check_tag_absent() {
  local tag=$1 rc=0
  "$GH" api "repos/$TAP/git/ref/tags/$tag" >/dev/null 2>"$TMP/gh.err" || rc=$?
  if [ "$rc" -eq 0 ]; then
    die "tag $tag already exists"
  fi
  grep -q 'HTTP 404' "$TMP/gh.err" || die "cannot query tag $tag"
}

# ---------------------------------------------------------------- tap repo

tap_git() {
  "$GIT" -C "$REPO_DIR" "$@"
}

check_tap() {
  local v
  [ -z "$(tap_git status --porcelain)" ] || die "tap tree not clean"
  [ "$(tap_git rev-parse --abbrev-ref HEAD)" = main ] || die "tap not on main"
  tap_git fetch -q origin || die "cannot fetch origin"
  [ "$(tap_git rev-parse HEAD)" = "$(tap_git rev-parse origin/main)" ] || die "tap not equal to origin/main"
  for v in GIT_AUTHOR_IDENT GIT_COMMITTER_IDENT; do
    tap_git var $v 2>/dev/null | grep -q '@users\.noreply\.github\.com> ' ||
      die "git user.email must be a users.noreply.github.com address"
  done
}

# render_matches_head <render-dir> <cli>: do the managed paths at HEAD equal the render?
render_matches_head() {
  local rd=$1 cli=$2 p
  for p in $(managed_paths "$cli"); do
    if [ -f "$rd/$p" ]; then
      tap_git show "HEAD:$p" 2>/dev/null | cmp -s - "$rd/$p" || return 1
    else
      ! tap_git cat-file -e "HEAD:$p" 2>/dev/null || return 1
    fi
  done
}

# commit_render <render-dir> <cli> <subject>: write, stage, commit and push the render.
commit_render() {
  local rd=$1 cli=$2 subject=$3 p
  for p in $(managed_paths "$cli"); do
    if [ -f "$rd/$p" ]; then
      mkdir -p "$REPO_DIR/$(dirname "$p")" || die "cannot write $p"
      cp "$rd/$p" "$REPO_DIR/$p" || die "cannot write $p"
      tap_git add "$p" || die "cannot stage $p"
    else
      tap_git rm -q -f --ignore-unmatch "$p" >/dev/null || die "cannot stage removal of $p"
    fi
  done
  tap_git diff --cached --quiet && die "nothing to commit"
  if [ -n "$TRAILER" ]; then
    tap_git commit -q -m "$subject" -m "$TRAILER" || die "cannot commit"
  else
    tap_git commit -q -m "$subject" || die "cannot commit"
  fi
  if ! tap_git push -q origin main >/dev/null 2>&1; then
    # Two releases (arcanum and rune) may race on main: if origin moved, replay our one commit on top of it once,
    # but only if the managed paths still render exactly as intended (they do not overlap between the CLIs).
    if tap_git fetch -q origin >/dev/null 2>&1 &&
      [ "$(tap_git rev-parse HEAD~1)" != "$(tap_git rev-parse origin/main)" ] &&
      tap_git rebase -q origin/main >/dev/null 2>&1 &&
      render_matches_head "$rd" "$cli" &&
      tap_git push -q origin main >/dev/null 2>&1; then
      return 0
    fi
    tap_git rebase --abort >/dev/null 2>&1 || true
    tap_git reset -q --hard origin/main || die "push failed and reset failed"
    return 1
  fi
}

# ---------------------------------------------------------------- commands

cmd_publish() {
  [ $# -eq 4 ] || die "usage: publish.sh publish <cli> <version> <dist-dir>"
  local cli=$2 ver=$3 dist=$4
  check_cli "$cli"
  check_version "$ver"
  check_dist "$dist" "$cli" "$ver"
  local notes=(--notes "$cli $ver")
  if [ -n "$NOTES_FILE" ]; then
    [ -f "$NOTES_FILE" ] && [ -s "$NOTES_FILE" ] || die "notes file $NOTES_FILE is missing or empty"
    notes=(--notes-file "$NOTES_FILE")
  fi
  check_tap
  local tag="$cli-v$ver" rc f
  view_release "$tag"
  case $REL_STATE in
    published) die "release $tag already exists" ;;
    draft)
      release_matches_dist "$tag" "$dist" || die "draft $tag differs from $dist; delete it and rerun"
      check_tag_absent "$tag"
      ;;
    absent)
      check_tag_absent "$tag"
      local files=()
      while IFS= read -r f; do
        files+=("$dist/$f")
      done < <(ls "$dist" | LC_ALL=C sort)
      "$GH" release create "$tag" --repo "$TAP" --draft --title "$cli $ver" "${notes[@]}" "${files[@]}" >/dev/null ||
        die "cannot create release $tag"
      view_release "$tag"
      [ "$REL_STATE" = draft ] || die "cannot query release $tag"
      release_matches_dist "$tag" "$dist" || die "draft $tag differs from $dist; delete it and rerun"
      ;;
  esac

  local rd="$TMP/render"
  render_all "$cli" "$ver" "$dist/SHA256SUMS" "$rd"
  if render_matches_head "$rd" "$cli"; then
    :  # an earlier run already pushed the render: go straight to the release edit
  elif [ "$(tap_git log -1 --format=%s)" = "$cli $ver" ]; then
    die "tap HEAD is $cli $ver but differs from the render"
  else
    commit_render "$rd" "$cli" "$cli $ver" || die "push failed; release $tag left as draft"
  fi
  "$GH" release edit "$tag" --repo "$TAP" --draft=false >/dev/null || die "cannot publish release $tag"
}

cmd_rerender() {
  [ $# -eq 4 ] || die "usage: publish.sh rerender <cli> <version> <dist-dir>"
  local cli=$2 ver=$3 dist=$4
  check_cli "$cli"
  check_version "$ver"
  check_dist "$dist" "$cli" "$ver"
  check_tap
  local tag="$cli-v$ver"
  view_release "$tag"
  case $REL_STATE in
    absent) die "release $tag does not exist" ;;
    draft) die "release $tag is still a draft" ;;
  esac
  release_matches_dist "$tag" "$dist" || die "release $tag differs from $dist"
  local rd="$TMP/render"
  render_all "$cli" "$ver" "$dist/SHA256SUMS" "$rd"
  commit_render "$rd" "$cli" "$cli $ver: formula update" || die "push failed; tap left unchanged"
}

[ $# -ge 1 ] || die "usage: publish.sh render|publish|rerender ..."
case $1 in
  render) cmd_render "$@" ;;
  publish) cmd_publish "$@" ;;
  rerender) cmd_rerender "$@" ;;
  *) die "unknown command $1" ;;
esac
