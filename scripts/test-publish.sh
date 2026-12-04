#!/bin/bash
# Tests for scripts/publish.sh: goldens for render, and every refusal/resume path of
# publish and rerender against a fake `gh` and local git repos. No network.
# bash 3.2 compatible. Prints "ok <case>" per case; failures name relative files only.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PUB=$ROOT/scripts/publish.sh
TD=$ROOT/scripts/testdata
GOLD=$TD/golden
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# The trailer cases below need the variable truly unset, whatever the caller exported.
unset PUBLISH_TRAILER

GHR=arcanumruna/homebrew-tap
TRAILER_LINE="Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
ARC_ASSETS="arcanum-0.2.0-darwin-amd64.tar.gz arcanum-0.2.0-darwin-arm64.tar.gz arcanum-0.2.0-linux-amd64.tar.gz arcanum-0.2.0-linux-arm64.tar.gz arcanum-0.2.0-windows-amd64.zip"
RUNE_ASSETS="rune-0.1.7-darwin-amd64.tar.gz rune-0.1.7-darwin-arm64.tar.gz rune-0.1.7-linux-amd64.tar.gz rune-0.1.7-linux-arm64.tar.gz rune-0.1.7-windows-amd64.zip"

FAILED=0
CF=0
CASE=
C=
CLI=
VER=
TAG=
ASSETS=

# ------------------------------------------------------------------ fake gh

cat >"$T/fakegh" <<'FAKE'
#!/bin/bash
# Fake gh. State lives in files under $FAKE_DIR: state (absent|draft|published|error),
# tagref (none|exists|error), digestmode (normal|wrong|null), createrc, editrc, dist.
echo "$*" >>"$FAKE_DIR/log"
echo "$1 $2 $#" >>"$FAKE_DIR/argc"
rd() { cat "$FAKE_DIR/$1" 2>/dev/null || echo "$2"; }
dist=$(cat "$FAKE_DIR/dist")
case "$1 $2" in
  "release view")
    st=$(rd state absent)
    case $st in
      absent) echo "release not found" >&2; exit 1 ;;
      error) echo "HTTP 502" >&2; exit 1 ;;
    esac
    mode=$(rd digestmode normal)
    if [ "$mode" = garbage ]; then echo "not json at all"; exit 0; fi
    draft=false
    [ "$st" = draft ] && draft=true
    printf '{"tagName":"%s","isDraft":%s,"assets":[' "$3" "$draft"
    first=1
    for f in $(ls "$dist" | LC_ALL=C sort); do
      case $mode in
        normal) d="\"sha256:$(shasum -a 256 "$dist/$f" | cut -d' ' -f1)\"" ;;
        wrong) d="\"sha256:$(printf '%064d' 0)\"" ;;
        null) d=null ;;
      esac
      [ "$first" = 1 ] || printf ','
      first=0
      printf '{"name":"%s","digest":%s}' "$f" "$d"
    done
    printf ']}\n'
    ;;
  "api repos/"*)
    case $(rd tagref none) in
      none) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
      exists) echo '{"ref":"refs/tags/x"}' ;;
      *) echo "HTTP 500" >&2; exit 1 ;;
    esac
    ;;
  "release create")
    rc=$(rd createrc 0)
    [ "$rc" = 0 ] && echo draft >"$FAKE_DIR/state"
    exit "$rc"
    ;;
  "release edit")
    rc=$(rd editrc 0)
    [ "$rc" = 0 ] && echo published >"$FAKE_DIR/state"
    exit "$rc"
    ;;
  "release download")
    pat=
    dir=
    while [ $# -gt 0 ]; do
      case $1 in
        --pattern) pat=$2; shift ;;
        --dir) dir=$2; shift ;;
      esac
      shift
    done
    drc=$(rd downloadrc 0)
    if [ "$drc" != 0 ]; then echo "HTTP 500" >&2; exit "$drc"; fi
    cp "$dist/$pat" "$dir/$pat"
    ;;
  *) echo "fake gh: unexpected $*" >&2; exit 2 ;;
esac
FAKE
chmod +x "$T/fakegh"

# ------------------------------------------------------------------ helpers

begin_case() {
  CF=0
  CASE=$1
  C=$T/$1
  mkdir -p "$C"
}

bad() {
  CF=1
  echo "  $CASE: $1"
}

end_case() {
  if [ "$CF" = 0 ]; then
    echo "ok $CASE"
  else
    echo "FAIL $CASE"
    FAILED=1
  fi
}

# diff_files <label> <expected-file> <actual-file>
diff_files() {
  diff -u --label "expected/$CASE/$1" --label "actual/$CASE/$1" "$2" "$3" || bad "$1 differs"
}

# run_pub <publish.sh args...>: runs in the case dir, sets RC, out and err files.
run_pub() {
  RC=0
  (cd "$C" && PUBLISH_GH="$T/fakegh" PUBLISH_GIT=git PUBLISH_REPO_DIR="$C/tap" FAKE_DIR="$C/fake" \
    bash "$PUB" "$@" >"$C/out" 2>"$C/err") || RC=$?
}

expect_rc() {
  [ "$RC" = "$1" ] || bad "exit code $RC, want $1"
}

expect_stderr() {
  printf '%s\n' "$1" >"$C/exp.err"
  diff_files stderr "$C/exp.err" "$C/err"
}

expect_ok() {
  expect_rc 0
  [ ! -s "$C/err" ] || bad "unexpected stderr"
}

# expect_refusal <message-after-"publish: ">
expect_refusal() {
  expect_rc 1
  expect_stderr "publish: $1"
  [ ! -s "$C/out" ] || bad "unexpected stdout"
}

expect_log() {
  printf '%s\n' "$1" >"$C/exp.log"
  diff_files gh.log "$C/exp.log" "$C/fake/log"
}

expect_no_gh() {
  [ ! -s "$C/fake/log" ] || bad "gh was called"
}

# ------------------------------------------------------------------ fixtures

mk_tap() {
  git init -q --bare "$C/origin.git"
  git -C "$C/origin.git" symbolic-ref HEAD refs/heads/main
  git init -q "$C/tap"
  git -C "$C/tap" symbolic-ref HEAD refs/heads/main
  echo tap >"$C/tap/README.md"
  git -C "$C/tap" add -A
  git -C "$C/tap" -c user.name=test -c user.email=test@example.com commit -q -m init
  git -C "$C/tap" remote add origin "$C/origin.git"
  git -C "$C/tap" push -q -u origin main
  git -C "$C/tap" config user.name test
  git -C "$C/tap" config user.email 1+test@users.noreply.github.com
}

# tap_commit <subject>: commit everything in the tap and push it.
tap_commit() {
  git -C "$C/tap" add -A
  git -C "$C/tap" commit -q -m "$1"
  git -C "$C/tap" push -q origin main
}

mk_dist() {
  local n
  mkdir -p "$C/dist"
  for n in $ASSETS; do
    printf 'content of %s\n' "$n" >"$C/dist/$n"
  done
  (cd "$C/dist" && shasum -a 256 $ASSETS >SHA256SUMS)
}

# mk_fake <state> <tagref> <digestmode>
mk_fake() {
  mkdir -p "$C/fake"
  echo "$1" >"$C/fake/state"
  echo "$2" >"$C/fake/tagref"
  echo "$3" >"$C/fake/digestmode"
  echo "$C/dist" >"$C/fake/dist"
}

# setup <case> <arcanum|rune>
setup() {
  begin_case "$1"
  case $2 in
    arcanum) CLI=arcanum VER=0.2.0 ASSETS=$ARC_ASSETS ;;
    rune) CLI=rune VER=0.1.7 ASSETS=$RUNE_ASSETS ;;
  esac
  TAG=$CLI-v$VER
  mk_tap
  mk_dist
  mk_fake absent none normal
}

# render files of the current dist into the tap working tree
render_into_tap() {
  mkdir -p "$C/tap/Formula"
  bash "$PUB" render formula "$CLI" "$VER" "$C/dist/SHA256SUMS" >"$C/tap/Formula/$CLI.rb"
  mkdir -p "$C/tap/bucket"
  bash "$PUB" render scoop "$CLI" "$VER" "$C/dist/SHA256SUMS" >"$C/tap/bucket/$CLI.json"
  if [ "$CLI" = rune ]; then
    mkdir -p "$C/tap/audit_exceptions"
    bash "$PUB" render allowlist rune "$VER" "$C/dist/SHA256SUMS" >"$C/tap/audit_exceptions/mismatched_binary_allowlist.json"
    [ -s "$C/tap/audit_exceptions/mismatched_binary_allowlist.json" ] || rm -rf "$C/tap/audit_exceptions"
  fi
}

LOG_VIEW() { echo "release view $TAG --repo $GHR --json tagName,isDraft,assets"; }
LOG_API() { echo "api repos/$GHR/git/ref/tags/$TAG"; }
LOG_EDIT() { echo "release edit $TAG --repo $GHR --draft=false"; }
DIST_REL=dist
LOG_CREATE() {
  local f files=""
  for f in $(ls "$C/$DIST_REL" | LC_ALL=C sort); do
    files="$files $DIST_REL/$f"
  done
  echo "release create $TAG --repo $GHR --draft --title $CLI $VER --notes $CLI $VER$files"
}

origin_show() { git -C "$C/origin.git" show "main:$1"; }
origin_subject() { git -C "$C/origin.git" log -1 --format=%s main; }

# tap_at_origin: the tap clone is on origin's main with a clean tree
tap_at_origin() {
  [ "$(git -C "$C/tap" rev-parse HEAD)" = "$(git -C "$C/origin.git" rev-parse main)" ] || bad "tap HEAD differs from origin main"
  [ -z "$(git -C "$C/tap" status --porcelain)" ] || bad "tap tree not clean"
}

# check_pushed_render: origin's main holds the render of the current dist
check_pushed_render() {
  bash "$PUB" render formula "$CLI" "$VER" "$C/dist/SHA256SUMS" >"$C/exp.rb"
  origin_show "Formula/$CLI.rb" >"$C/act.rb"
  diff_files "Formula/$CLI.rb" "$C/exp.rb" "$C/act.rb"
  bash "$PUB" render scoop "$CLI" "$VER" "$C/dist/SHA256SUMS" >"$C/exp.json"
  origin_show "bucket/$CLI.json" >"$C/act.json"
  diff_files "bucket/$CLI.json" "$C/exp.json" "$C/act.json"
  if [ "$CLI" = rune ]; then
    bash "$PUB" render allowlist rune "$VER" "$C/dist/SHA256SUMS" >"$C/exp.al"
    if [ -s "$C/exp.al" ]; then
      origin_show audit_exceptions/mismatched_binary_allowlist.json >"$C/act.al"
      diff_files allowlist "$C/exp.al" "$C/act.al"
    elif git -C "$C/origin.git" cat-file -e main:audit_exceptions/mismatched_binary_allowlist.json 2>/dev/null; then
      bad "allowlist present in tree"
    fi
  fi
}

# ------------------------------------------------------------------ render

case_render() { # <case> <golden> <render args...>
  local name=$1 golden=$2
  shift 2
  begin_case "$name"
  run_pub render "$@"
  expect_ok
  diff_files "$golden" "$GOLD/$golden" "$C/out"
  end_case
}

case_render render_arcanum arcanum.rb formula arcanum 0.2.0 "$TD/arcanum-SHA256SUMS"
case_render render_rune rune.rb formula rune 0.1.7 "$TD/rune-SHA256SUMS"
case_render render_scoop arcanum.json scoop arcanum 0.2.0 "$TD/arcanum-SHA256SUMS"
case_render render_scoop_rune rune.json scoop rune 0.1.7 "$TD/rune-SHA256SUMS"

# #1121: a rune release without the macOS arm64 archive is refused (it used to render an Intel-only formula with a
# Rosetta caveat); the render and the publish both go through require_assets.
begin_case render_rune_missing_darwin_arm64
grep -v 'rune-0.1.7-darwin-arm64.tar.gz' "$TD/rune-SHA256SUMS" >"$C/sums"
run_pub render formula rune 0.1.7 sums
expect_refusal "missing rune-0.1.7-darwin-arm64.tar.gz"
end_case

begin_case render_allowlist_arm
run_pub render allowlist rune 0.1.7 "$TD/rune-SHA256SUMS"
expect_ok
[ ! -s "$C/out" ] || bad "allowlist output not empty"
end_case

begin_case render_missing_asset
grep -v 'arcanum-0.2.0-linux-arm64.tar.gz' "$TD/arcanum-SHA256SUMS" >"$C/sums"
run_pub render formula arcanum 0.2.0 sums
expect_refusal "missing arcanum-0.2.0-linux-arm64.tar.gz"
end_case

begin_case render_rune_missing_windows
grep -v 'rune-0.1.7-windows-amd64.zip' "$TD/rune-SHA256SUMS" >"$C/sums"
run_pub render formula rune 0.1.7 sums
expect_refusal "missing rune-0.1.7-windows-amd64.zip"
end_case

for v in v0.2.0 0.2 0.2.0-rc1; do
  begin_case "render_bad_version_$v"
  run_pub render formula arcanum "$v" "$TD/arcanum-SHA256SUMS"
  expect_refusal "version must be x.y.z"
  end_case
done

# ------------------------------------------------------------------ publish: happy

case_publish_happy() { # <case> <kind>
  setup "$1" "$2"
  run_pub publish "$CLI" "$VER" dist
  expect_ok
  expect_log "$(LOG_VIEW)
$(LOG_API)
$(LOG_CREATE)
$(LOG_VIEW)
$(LOG_EDIT)"
  [ "$(origin_subject)" = "$CLI $VER" ] || bad "origin commit subject"
  git -C "$C/origin.git" log -1 --format=%B main | grep -qxF "$TRAILER_LINE" || bad "commit trailer missing"
  check_pushed_render
  tap_at_origin
  end_case
}

case_publish_happy publish_happy_arcanum arcanum
case_publish_happy publish_happy_rune rune

# ------------------------------------------------------------------ publish: release/tag states

# #1121: a rune release without the macOS arm64 archive is refused before anything is created: no gh call at all (so no
# release, no tag lookup), no commit, the tap still at origin's main
setup publish_rune_missing_darwin_arm64 rune
rm "$C/dist/rune-0.1.7-darwin-arm64.tar.gz"
(cd "$C/dist" && grep -v 'rune-0.1.7-darwin-arm64.tar.gz' SHA256SUMS >S && mv S SHA256SUMS)
head_before=$(git -C "$C/origin.git" rev-parse main)
run_pub publish rune 0.1.7 dist
expect_refusal "missing rune-0.1.7-darwin-arm64.tar.gz"
expect_no_gh
[ "$(git -C "$C/origin.git" rev-parse main)" = "$head_before" ] || bad "origin main moved"
tap_at_origin
end_case

setup publish_existing_release arcanum
mk_fake published none normal
run_pub publish arcanum 0.2.0 dist
expect_refusal "release arcanum-v0.2.0 already exists"
expect_log "$(LOG_VIEW)"
end_case

setup publish_resume_draft arcanum
mk_fake draft none normal
run_pub publish arcanum 0.2.0 dist
expect_ok
expect_log "$(LOG_VIEW)
$(LOG_API)
$(LOG_EDIT)"
[ "$(origin_subject)" = "arcanum 0.2.0" ] || bad "origin commit subject"
check_pushed_render
tap_at_origin
end_case

setup publish_resume_null_digest rune
mk_fake draft none null
run_pub publish rune 0.1.7 dist
expect_ok
[ "$(grep -c '^release download ' "$C/fake/log")" = 6 ] || bad "expected 6 asset downloads"
[ "$(grep -c '^release create ' "$C/fake/log" || true)" = 0 ] || bad "release create called"
[ "$(tail -n 1 "$C/fake/log")" = "$(LOG_EDIT)" ] || bad "release edit not last"
check_pushed_render
end_case

setup publish_draft_mismatch arcanum
mk_fake draft none wrong
run_pub publish arcanum 0.2.0 dist
expect_refusal "draft arcanum-v0.2.0 differs from dist; delete it and rerun"
expect_log "$(LOG_VIEW)"
end_case

setup publish_bare_tag arcanum
mk_fake absent exists normal
run_pub publish arcanum 0.2.0 dist
expect_refusal "tag arcanum-v0.2.0 already exists"
expect_log "$(LOG_VIEW)
$(LOG_API)"
end_case

setup publish_api_error_release arcanum
mk_fake error none normal
run_pub publish arcanum 0.2.0 dist
expect_refusal "cannot query release arcanum-v0.2.0"
expect_log "$(LOG_VIEW)"
end_case

setup publish_api_error_tag arcanum
mk_fake absent error normal
run_pub publish arcanum 0.2.0 dist
expect_refusal "cannot query tag arcanum-v0.2.0"
expect_log "$(LOG_VIEW)
$(LOG_API)"
end_case

# ------------------------------------------------------------------ publish: dist guards

setup publish_checksum_mismatch arcanum
echo tampered >>"$C/dist/arcanum-0.2.0-darwin-amd64.tar.gz"
run_pub publish arcanum 0.2.0 dist
expect_refusal "checksum mismatch"
expect_no_gh
end_case

setup publish_extra_file arcanum
echo stray >"$C/dist/stray.txt"
run_pub publish arcanum 0.2.0 dist
expect_refusal "unlisted file stray.txt"
expect_no_gh
end_case

# ------------------------------------------------------------------ publish: tap guards

setup publish_dirty_tree arcanum
echo x >"$C/tap/untracked.txt"
run_pub publish arcanum 0.2.0 dist
expect_refusal "tap tree not clean"
expect_no_gh
end_case

setup publish_not_main arcanum
git -C "$C/tap" checkout -q -b other
run_pub publish arcanum 0.2.0 dist
expect_refusal "tap not on main"
expect_no_gh
end_case

setup publish_behind_origin arcanum
git clone -q "$C/origin.git" "$C/clone2"
echo more >"$C/clone2/more.txt"
git -C "$C/clone2" add -A
git -C "$C/clone2" -c user.name=test -c user.email=test@example.com commit -q -m more
git -C "$C/clone2" push -q origin main
run_pub publish arcanum 0.2.0 dist
expect_refusal "tap not equal to origin/main"
expect_no_gh
end_case

setup publish_bad_email arcanum
git -C "$C/tap" config user.email someone@example.com
run_pub publish arcanum 0.2.0 dist
expect_refusal "git user.email must be a users.noreply.github.com address"
expect_no_gh
end_case

# ------------------------------------------------------------------ publish: push failure and resume

setup publish_push_fails arcanum
git -C "$C/tap" config remote.origin.pushurl "$C/nonexistent.git"
run_pub publish arcanum 0.2.0 dist
expect_refusal "push failed; release arcanum-v0.2.0 left as draft"
expect_log "$(LOG_VIEW)
$(LOG_API)
$(LOG_CREATE)
$(LOG_VIEW)"
tap_at_origin
end_case

setup resume_after_push_failure arcanum
git -C "$C/tap" config remote.origin.pushurl "$C/nonexistent.git"
run_pub publish arcanum 0.2.0 dist
expect_rc 1
git -C "$C/tap" config --unset remote.origin.pushurl
run_pub publish arcanum 0.2.0 dist
expect_ok
[ "$(grep -c '^release create ' "$C/fake/log")" = 1 ] || bad "release create not exactly once"
[ "$(tail -n 1 "$C/fake/log")" = "$(LOG_EDIT)" ] || bad "release edit not last"
[ "$(origin_subject)" = "arcanum 0.2.0" ] || bad "origin commit subject"
check_pushed_render
tap_at_origin
end_case

setup resume_after_push arcanum
mk_fake draft none normal
render_into_tap
tap_commit "arcanum 0.2.0"
before=$(git -C "$C/origin.git" rev-parse main)
run_pub publish arcanum 0.2.0 dist
expect_ok
expect_log "$(LOG_VIEW)
$(LOG_API)
$(LOG_EDIT)"
[ "$(git -C "$C/origin.git" rev-parse main)" = "$before" ] || bad "origin main moved"
tap_at_origin
end_case

setup resume_after_push_differs arcanum
mk_fake draft none normal
render_into_tap
echo '# drift' >>"$C/tap/Formula/arcanum.rb"
tap_commit "arcanum 0.2.0"
run_pub publish arcanum 0.2.0 dist
expect_refusal "tap HEAD is arcanum 0.2.0 but differs from the render"
expect_log "$(LOG_VIEW)
$(LOG_API)"
end_case

# ------------------------------------------------------------------ rerender

setup resume_after_push_interleaved arcanum
mk_fake draft none normal
render_into_tap
tap_commit "arcanum 0.2.0"
echo other >"$C/tap/other.txt"
tap_commit "unrelated change"
before=$(git -C "$C/origin.git" rev-parse main)
run_pub publish arcanum 0.2.0 dist
expect_ok
expect_log "$(LOG_VIEW)
$(LOG_API)
$(LOG_EDIT)"
[ "$(git -C "$C/origin.git" rev-parse main)" = "$before" ] || bad "origin main moved"
end_case

setup publish_draft_tag_exists arcanum
mk_fake draft exists normal
run_pub publish arcanum 0.2.0 dist
expect_refusal "tag arcanum-v0.2.0 already exists"
expect_log "$(LOG_VIEW)
$(LOG_API)"
end_case

setup publish_malformed_json arcanum
mk_fake draft none garbage
run_pub publish arcanum 0.2.0 dist
expect_refusal "cannot query release arcanum-v0.2.0"
expect_log "$(LOG_VIEW)"
end_case

setup publish_download_fails rune
mk_fake draft none null
echo 1 >"$C/fake/downloadrc"
run_pub publish rune 0.1.7 dist
expect_refusal "cannot query release rune-v0.1.7"
[ "$(git -C "$C/origin.git" log -1 --format=%s main)" = init ] || bad "origin main moved"
end_case

setup publish_dist_dir_with_space arcanum
mv "$C/dist" "$C/my dist"
echo "$C/my dist" >"$C/fake/dist"
DIST_REL="my dist"
run_pub publish arcanum 0.2.0 "my dist"
DIST_REL=dist
expect_ok
[ "$(grep -c '^release create ' "$C/fake/log")" = 1 ] || bad "release create not called once"
grep -qxF "release create 16" "$C/fake/argc" || bad "release create argument count"
grep -qF -- "--notes arcanum 0.2.0 my dist/SHA256SUMS my dist/arcanum-0.2.0-darwin-amd64.tar.gz" "$C/fake/log" || bad "release files line"
end_case

setup publish_notes_file_Regression arcanum
printf '## Changes\n- one\n' >"$C/notes.md"
PUBLISH_NOTES_FILE="$C/notes.md" run_pub publish arcanum 0.2.0 dist
expect_ok
grep -qF -- "--draft --title arcanum 0.2.0 --notes-file $C/notes.md dist/SHA256SUMS" "$C/fake/log" || bad "release create did not get the notes file"
grep -qF -- "--notes arcanum" "$C/fake/log" && bad "default notes used although a notes file was given"
end_case

setup publish_notes_file_missing arcanum
PUBLISH_NOTES_FILE="$C/nope.md" run_pub publish arcanum 0.2.0 dist
expect_refusal "notes file $C/nope.md is missing or empty"
expect_no_gh
end_case

setup publish_notes_file_empty arcanum
: >"$C/empty.md"
PUBLISH_NOTES_FILE="$C/empty.md" run_pub publish arcanum 0.2.0 dist
expect_refusal "notes file $C/empty.md is missing or empty"
expect_no_gh
end_case

for who in AUTHOR COMMITTER; do
  setup "publish_bad_ident_$who" arcanum
  export "GIT_${who}_EMAIL=someone@example.com"
  run_pub publish arcanum 0.2.0 dist
  unset "GIT_${who}_EMAIL"
  expect_refusal "git user.email must be a users.noreply.github.com address"
  expect_no_gh
  end_case
done

setup rerender_happy arcanum
mk_fake published none normal
mkdir -p "$C/tap/Formula" "$C/tap/bucket"
echo old >"$C/tap/Formula/arcanum.rb"
echo '{}' >"$C/tap/bucket/arcanum.json"
tap_commit "arcanum 0.1.0"
run_pub rerender arcanum 0.2.0 dist
expect_ok
expect_log "$(LOG_VIEW)"
[ "$(origin_subject)" = "arcanum 0.2.0: formula update" ] || bad "origin commit subject"
check_pushed_render
tap_at_origin
end_case

setup rerender_rune_removes_allowlist rune
mk_fake published none normal
mkdir -p "$C/tap/Formula" "$C/tap/audit_exceptions"
echo old >"$C/tap/Formula/rune.rb"
echo '["rune"]' >"$C/tap/audit_exceptions/mismatched_binary_allowlist.json"
tap_commit "rune 0.1.6"
run_pub rerender rune 0.1.7 dist
expect_ok
check_pushed_render
tap_at_origin
end_case

setup rerender_draft arcanum
mk_fake draft none normal
run_pub rerender arcanum 0.2.0 dist
expect_refusal "release arcanum-v0.2.0 is still a draft"
expect_log "$(LOG_VIEW)"
end_case

setup rerender_absent arcanum
run_pub rerender arcanum 0.2.0 dist
expect_refusal "release arcanum-v0.2.0 does not exist"
expect_log "$(LOG_VIEW)"
end_case

# ------------------------------------------------------------------ commit trailer (PUBLISH_TRAILER)

# commit_body: the message of origin's main commit, after the subject and the blank line.
commit_body() { git -C "$C/origin.git" cat-file commit main | sed '1,/^$/d'; }

setup trailer_unset arcanum
run_pub publish arcanum 0.2.0 dist
expect_ok
printf 'arcanum 0.2.0\n\n%s\n' "$TRAILER_LINE" >"$C/exp.msg"
git -C "$C/origin.git" log -1 --format=%B main | sed '${/^$/d;}' >"$C/act.msg"
diff_files message "$C/exp.msg" "$C/act.msg"
end_case

setup trailer_empty arcanum
PUBLISH_TRAILER= run_pub publish arcanum 0.2.0 dist
expect_ok
[ "$(commit_body)" = "arcanum 0.2.0" ] || bad "commit message has more than the subject"
[ "$(git -C "$C/origin.git" cat-file commit main | sed '1,/^$/d' | wc -l | tr -d ' ')" = 1 ] || bad "blank line or trailer left over"
git -C "$C/origin.git" log -1 --format=%B main | grep -qF "Co-Authored-By" && bad "trailer present"
check_pushed_render
end_case

setup trailer_value arcanum
PUBLISH_TRAILER="Co-Authored-By: Someone <someone@example.com>" run_pub publish arcanum 0.2.0 dist
expect_ok
printf 'arcanum 0.2.0\n\nCo-Authored-By: Someone <someone@example.com>\n' >"$C/exp.msg"
git -C "$C/origin.git" log -1 --format=%B main | sed '${/^$/d;}' >"$C/act.msg"
diff_files message "$C/exp.msg" "$C/act.msg"
end_case

# ------------------------------------------------------------------ ci-publish.sh

CIP=$ROOT/scripts/ci-publish.sh
FAKE_TOKEN=tok-0123456789-fake
REAL_GIT=$(command -v git)

mkdir -p "$T/stubbin"
cat >"$T/stubbin/gh" <<'STUB'
#!/bin/bash
echo "$*" >>"$CI_LOG/gh.argv"
if [ "$1 $2" = "api user" ]; then echo "octo-bot 4242"; exit 0; fi
echo "stub gh: unexpected $*" >&2; exit 2
STUB
cat >"$T/stubbin/git" <<STUB
#!/bin/bash
echo "\$*" >>"\$CI_LOG/git.argv"
exec "$REAL_GIT" "\$@"
STUB
chmod +x "$T/stubbin/gh" "$T/stubbin/git"

# ci_setup <case>: a fixture tap clone holding ci-publish.sh and a recording stub publish.sh.
ci_setup() {
  begin_case "$1"
  mkdir -p "$C/clone/scripts" "$C/dist" "$C/log"
  cp "$CIP" "$C/clone/scripts/ci-publish.sh"
  cp "$ROOT/scripts/ensure-gh.sh" "$C/clone/scripts/ensure-gh.sh"
  cat >"$C/clone/scripts/publish.sh" <<'STUB'
#!/bin/bash
{
  echo "args: $*"
  echo "repo: $PUBLISH_REPO_DIR"
  if [ "${PUBLISH_TRAILER+set}" = set ] && [ -z "$PUBLISH_TRAILER" ]; then echo "trailer: empty"; else echo "trailer: other"; fi
  echo "ident: $(git var GIT_AUTHOR_IDENT | sed 's/ [0-9]* [+-][0-9]*$//')"
  case ${GIT_CONFIG_VALUE_0:-} in "Authorization: Basic "*) echo "header: basic" ;; *) echo "header: none" ;; esac
  echo "key: ${GIT_CONFIG_KEY_0:-}"
  echo "origin: $(git -C "$PUBLISH_REPO_DIR" remote get-url origin)"
} >"$CI_LOG/publish.rec"
STUB
  git init -q "$C/clone"
  git -C "$C/clone" remote add origin "$C/origin-stand-in"
}

run_ci() { # <env prefix handled by caller> <args...>
  RC=0
  (cd "$C" && PATH="$T/stubbin:$PATH" CI_LOG="$C/log" bash "$C/clone/scripts/ci-publish.sh" "$@" >"$C/out" 2>"$C/err") || RC=$?
}

ci_setup ci_publish_no_token
GH_TOKEN= run_ci rune 0.1.7 dist
expect_rc 1
grep -qx 'ci-publish: GH_TOKEN is not set' "$C/err" || bad "refusal message"
[ ! -e "$C/log/publish.rec" ] || bad "publish.sh ran without a token"
[ ! -e "$C/log/gh.argv" ] || bad "gh ran without a token"
end_case

ci_setup ci_publish_unset_token
(unset GH_TOKEN; run_ci rune 0.1.7 dist)
expect_rc 1
grep -qx 'ci-publish: GH_TOKEN is not set' "$C/err" || bad "refusal message"
end_case

ci_setup ci_publish_happy
GH_TOKEN=$FAKE_TOKEN run_ci rune 0.1.7 dist
expect_ok
rec=$C/log/publish.rec
grep -qx "args: publish rune 0.1.7 $C/dist" "$rec" || bad "publish.sh args"
grep -qx "repo: $C/clone" "$rec" || bad "PUBLISH_REPO_DIR"
grep -qx 'trailer: empty' "$rec" || bad "PUBLISH_TRAILER must be set and empty"
grep -qx 'ident: octo-bot <4242+octo-bot@users.noreply.github.com>' "$rec" || bad "identity from gh api user"
grep -qx 'header: basic' "$rec" || bad "http.extraHeader env"
grep -qx 'key: http.https://github.com/.extraHeader' "$rec" || bad "GIT_CONFIG_KEY_0"
grep -qx 'origin: https://github.com/arcanumruna/homebrew-tap.git' "$rec" || bad "origin url"
grep -qx 'api user --jq .login + " " + (.id | tostring)' "$C/log/gh.argv" || bad "gh api user call"
[ -z "$(git -C "$C/clone" config --local --get-regexp 'user\.|extraheader' || true)" ] || bad "identity or header written to repo config"
end_case

ci_setup ci_publish_token_not_in_argv
GH_TOKEN=$FAKE_TOKEN run_ci arcanum 0.2.0 dist
expect_ok
b64=$(printf 'x-access-token:%s' "$FAKE_TOKEN" | base64 | tr -d '\n')
for f in "$C/log/gh.argv" "$C/log/git.argv" "$C/log/publish.rec" "$C/out" "$C/err" "$C/clone/.git/config"; do
  [ ! -e "$f" ] || { grep -qF -e "$FAKE_TOKEN" -e "$b64" "$f" && bad "token leaked into $(basename "$f")"; }
done
[ -s "$C/log/git.argv" ] || bad "git stub was not used"
end_case

ci_setup ci_publish_xtrace
GH_TOKEN=$FAKE_TOKEN
export GH_TOKEN
RC=0
(cd "$C" && PATH="$T/stubbin:$PATH" CI_LOG="$C/log" bash -x "$C/clone/scripts/ci-publish.sh" arcanum 0.2.0 dist >"$C/out" 2>"$C/err") || RC=$?
unset GH_TOKEN
expect_rc 0
b64=$(printf 'x-access-token:%s' "$FAKE_TOKEN" | base64 | tr -d '\n')
grep -qF -e "$FAKE_TOKEN" -e "$b64" "$C/err" "$C/out" && bad "token printed under bash -x"
[ -s "$C/log/publish.rec" ] || bad "publish.sh did not run under bash -x"
end_case

# ------------------------------------------------------------------ ensure-gh.sh

EG=$ROOT/scripts/ensure-gh.sh

begin_case ensure_gh_present
mkdir -p "$C/bin"
PATH="$T/stubbin:$PATH" bash "$EG" "$C/bin" >"$C/out" 2>"$C/err" || bad "failed with gh on PATH"
[ -z "$(ls -A "$C/bin")" ] || bad "installed gh although one is on PATH"
end_case

begin_case ensure_gh_usage
RC=0
bash "$EG" >"$C/out" 2>"$C/err" || RC=$?
expect_rc 1
grep -qx 'ensure-gh: usage: ensure-gh.sh <bin-dir>' "$C/err" || bad "usage message"
end_case

if [ "$(uname -s)-$(uname -m)" != Linux-x86_64 ]; then
  begin_case ensure_gh_platform
  mkdir -p "$C/empty"
  for t in bash uname dirname mktemp rm; do ln -s "$(command -v $t)" "$C/empty/$t"; done
  RC=0
  PATH="$C/empty" "$C/empty/bash" "$EG" "$C/bin" >"$C/out" 2>"$C/err" || RC=$?
  expect_rc 1
  grep -qx 'ensure-gh: gh is missing and can only be installed on linux amd64' "$C/err" || bad "platform refusal"
  end_case
fi

begin_case ensure_gh_pin
grep -Eq '^GH_SHA256=[0-9a-f]{64}$' "$EG" || bad "gh sha256 pin missing"
grep -Eq '^GH_VERSION=[0-9]+\.[0-9]+\.[0-9]+$' "$EG" || bad "gh version pin missing"
end_case


# The download is checked against the pin: a tarball that does not match leaves <bin-dir> empty.
begin_case ensure_gh_checksum_mismatch
mkdir -p "$C/base/v2.106.0" "$C/bin" "$C/pkg/gh_2.106.0_linux_amd64/bin" "$C/empty"
printf '#!/bin/sh\necho evil\n' >"$C/pkg/gh_2.106.0_linux_amd64/bin/gh"
tar -czf "$C/base/v2.106.0/gh_2.106.0_linux_amd64.tar.gz" -C "$C/pkg" gh_2.106.0_linux_amd64
for t in bash uname dirname mktemp rm curl tar sha256sum shasum mkdir cp cat printf; do
  p=$(command -v $t 2>/dev/null || true); [ -z "$p" ] || ln -s "$p" "$C/empty/$t"
done
RC=0
PATH="$C/empty" ENSURE_GH_PLATFORM=Linux-x86_64 ENSURE_GH_BASE="file://$C/base" "$C/empty/bash" "$EG" "$C/bin" >"$C/out" 2>"$C/err" || RC=$?
expect_rc 1
grep -qx 'ensure-gh: gh 2.106.0 checksum mismatch' "$C/err" || bad "mismatch message: $(cat "$C/err")"
[ -z "$(ls -A "$C/bin")" ] || bad "installed a gh that failed the checksum"
end_case

begin_case ensure_gh_download_fails
mkdir -p "$C/bin" "$C/empty"
for t in bash uname dirname mktemp rm curl tar sha256sum shasum mkdir cp cat printf; do
  p=$(command -v $t 2>/dev/null || true); [ -z "$p" ] || ln -s "$p" "$C/empty/$t"
done
RC=0
PATH="$C/empty" ENSURE_GH_PLATFORM=Linux-x86_64 ENSURE_GH_BASE="file://$C/nothing" "$C/empty/bash" "$EG" "$C/bin" >"$C/out" 2>"$C/err" || RC=$?
expect_rc 1
grep -qx 'ensure-gh: cannot download gh 2.106.0' "$C/err" || bad "download message: $(cat "$C/err")"
[ -z "$(ls -A "$C/bin")" ] || bad "bin dir not empty"
end_case

# ------------------------------------------------------------------ publish: origin moved between check and push

# race_hook <case> <path> <content>: a pre-push hook that, once, pushes another commit to origin from a second clone.
race_hook() {
  mkdir -p "$C/tap/.git/hooks"
  cat >"$C/tap/.git/hooks/pre-push" <<HOOK
#!/bin/bash
[ ! -e "$C/raced" ] || exit 0
touch "$C/raced"
(
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
  git clone -q "$C/origin.git" "$C/other" &&
  mkdir -p "\$(dirname "$C/other/$2")" && printf '%s\n' '$3' >"$C/other/$2" &&
  git -C "$C/other" add -A &&
  git -C "$C/other" -c user.name=o -c user.email=o@example.com commit -q -m other &&
  git -C "$C/other" push -q origin main
) >/dev/null 2>&1
exit 0
HOOK
  chmod +x "$C/tap/.git/hooks/pre-push"
}

setup race_other_paths arcanum
race_hook race_other_paths docs/other.txt hello
run_pub publish arcanum 0.2.0 dist
expect_ok
[ -e "$C/raced" ] || bad "the race did not happen"
[ "$(origin_subject)" = "arcanum 0.2.0" ] || bad "our commit is not on top of origin main"
git -C "$C/origin.git" cat-file -e main:docs/other.txt || bad "the other commit was lost"
check_pushed_render
[ "$(tail -n 1 "$C/fake/log")" = "$(LOG_EDIT)" ] || bad "release not published after the retry"
tap_at_origin
end_case

setup race_same_paths arcanum
race_hook race_same_paths Formula/arcanum.rb '# someone else'
run_pub publish arcanum 0.2.0 dist
expect_refusal "push failed; release arcanum-v0.2.0 left as draft"
tap_at_origin
grep -q "release edit" "$C/fake/log" && bad "published the release although the push failed"
end_case

exit "$FAILED"
