#!/bin/bash
# Tests for git timeout protection, .git/HEAD branch-only fallback,
# slow-repo cooldown, GIT_STATUS_MODE (auto | branch | off), and perl fallback.
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
# shellcheck source=test-helpers.sh
. "$SCRIPT_DIR/test-helpers.sh"

PLUGIN="$REPO_ROOT/plugins/oh-my-status"
STATUSLINE="$PLUGIN/scripts/statusline.sh"
REAL_GIT="$(command -v git 2>/dev/null || true)"
[ -n "$REAL_JQ" ] || { echo "jq is required for these tests" >&2; exit 1; }
[ -n "$REAL_GIT" ] || { echo "git is required for these tests" >&2; exit 1; }

strip_ansi() { sed -E $'s/\033\\[[0-9;]*[a-zA-Z]//g'; }

NOGIT="$OMA_TEST_ROOT/nogit"; mkdir -p "$NOGIT"

min_json() {
  printf '%s' '{"cwd":"/tmp","session_id":"t1","conversation_id":"t1","model":{"id":"Gemini 4 Neon","display_name":"Gemini 4 Neon"},"workspace":{"current_dir":"/tmp"},"context_window":{"context_window_size":200000,"used_percentage":10}}'
}

mkrepo() {  # $1=dir $2=branch
  mkdir -p "$1"
  ( cd "$1" && "$REAL_GIT" init -q . && "$REAL_GIT" config user.email t@t.t && "$REAL_GIT" config user.name t \
      && printf 'line1\n' > f.txt && "$REAL_GIT" add f.txt && "$REAL_GIT" commit -qm init && "$REAL_GIT" branch -m "$2" )
}

render_in() {  # $1=dir ; rest = conf lines (env PATH / OMA_NOW_OVERRIDE inherited)
  local dir="$1"; shift
  local conf="$OMA_TEST_ROOT/git-timeout.conf"
  { printf 'THEME=catppuccin\nLAYOUT=pure\n'; local kv; for kv in "$@"; do printf '%s\n' "$kv"; done; } > "$conf"
  local err rc=0
  err=$(cd "$dir" && min_json | OMA_CONF="$conf" bash "$STATUSLINE" 2>&1 >"$OMA_TEST_ROOT/gt.out") || rc=$?
  REPLY=$(strip_ansi < "$OMA_TEST_ROOT/gt.out")
  assert_eq "0" "$rc" "statusline exit 0"
  assert_eq "" "$err" "statusline empty stderr"
}

printf 'Running git timeout and fallback tests\n\n'

# ---------------- _oma_git_head_branch ----------------
start_test "_oma_git_head_branch: normal, slash, unborn, detached, reftable, CRLF, gitfile, non-repo"
R="$OMA_TEST_ROOT/hb_repo"; mkrepo "$R" "feat/fix-9p"
b=$(cd "$R" && OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _oma_git_walk; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "feat/fix-9p" "$b" "branch with slash"

# Unborn branch (fresh git init, no commits)
U="$OMA_TEST_ROOT/hb_unborn"; mkdir -p "$U"
( cd "$U" && "$REAL_GIT" init -q . && printf 'ref: refs/heads/unborn-main\n' > .git/HEAD )
b=$(cd "$U" && OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _oma_git_walk; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "unborn-main" "$b" "unborn branch"

# Detached HEAD
printf '0123456789abcdef0123456789abcdef01234567\n' > "$U/.git/HEAD"
b=$(cd "$U" && OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _oma_git_walk; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "" "$b" "detached HEAD is empty"

# Reftable placeholder
printf 'ref: refs/heads/.invalid\n' > "$U/.git/HEAD"
b=$(cd "$U" && OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _oma_git_walk; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "" "$b" "reftable .invalid placeholder is empty"

# CRLF line ending
printf 'ref: refs/heads/win-branch\r\n' > "$U/.git/HEAD"
b=$(cd "$U" && OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _oma_git_walk; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "win-branch" "$b" "CRLF stripped"

# Worktree / gitfile with CRLF
WT="$OMA_TEST_ROOT/hb_wt"; WTGD="$OMA_TEST_ROOT/hb_wt_gd"
mkdir -p "$WT" "$WTGD"
printf 'gitdir: %s\r\n' "$WTGD" > "$WT/.git"
printf 'ref: refs/heads/wt/feature\n' > "$WTGD/HEAD"
b=$(cd "$WT" && OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _oma_git_walk; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "wt/feature" "$b" "worktree gitfile"

# GIT_DIR fallback when _OMA_GIT_DIR is unset (env mode)
b=$(cd "$NOGIT" && GIT_DIR="$WTGD" OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _oma_git_walk; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "wt/feature" "$b" "GIT_DIR env fallback"

# Fallback walk when _OMA_GIT_DIR is empty (simulates bash < 5 skip)
b=$(cd "$R" && OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _OMA_GIT_DIR=""; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "feat/fix-9p" "$b" "walk fallback when _OMA_GIT_DIR unset"

# Non-repo
b=$(cd "$NOGIT" && OMA_TEST_LIB_ONLY=1 bash -c '. "$1"; _oma_git_walk; _oma_git_head_branch; printf "%s" "$REPLY"' _ "$STATUSLINE")
assert_eq "" "$b" "non-repo is empty"
end_test

# ---------------- GIT_STATUS_MODE=branch / off ----------------
start_test "GIT_STATUS_MODE=branch and off never invoke git"
R="$OMA_TEST_ROOT/mode_repo"; mkrepo "$R" "fast-branch"
echo change >> "$R/f.txt"; echo new > "$R/new.txt"
SPY_BIN="$OMA_TEST_ROOT/spybin"; SPY_LOG="$OMA_TEST_ROOT/spy.log"; mkdir -p "$SPY_BIN"
cat > "$SPY_BIN/git" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$SPY_LOG"
exit 99
EOF
chmod +x "$SPY_BIN/git"

PATH="$SPY_BIN:$PATH" render_in "$R" GIT_STATUS_MODE=branch
assert_contains "$REPLY" "(fast-branch)" "branch mode shows branch from HEAD"
assert_not_contains "$REPLY" "+1" "branch mode omits untracked count"
assert_not_contains "$REPLY" "~1" "branch mode omits modified count"
assert_file_missing "$SPY_LOG" "branch mode never called git"

PATH="$SPY_BIN:$PATH" render_in "$R" GIT_STATUS_MODE=off
assert_not_contains "$REPLY" "(fast-branch)" "off mode hides branch"
assert_file_missing "$SPY_LOG" "off mode never called git"

PATH="$SPY_BIN:$PATH" render_in "$NOGIT" GIT_STATUS_MODE=branch
assert_not_contains "$REPLY" "(" "branch mode outside repo shows no branch"
assert_file_missing "$SPY_LOG" "branch mode outside repo never called git"
end_test

# ---------------- Timeout + .git/HEAD degradation + slow cooldown ----------------
start_test "slow git status times out, degrades to .git/HEAD, cools down, tracks HEAD switch, and recovers"
R="$OMA_TEST_ROOT/slow_repo"; mkrepo "$R" "slow/branch"
echo mod >> "$R/f.txt"; echo added > "$R/new.txt"
HANG_BIN="$OMA_TEST_ROOT/hangbin"; HANG_LOG="$OMA_TEST_ROOT/hang.log"; mkdir -p "$HANG_BIN"
cat > "$HANG_BIN/git" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >> "$HANG_LOG"
exec sleep 10
EOF
chmod +x "$HANG_BIN/git"

# First render: hits GIT_TIMEOUT=1, degrades to .git/HEAD, does NOT run legacy git
t0=$SECONDS
PATH="$HANG_BIN:$PATH" OMA_NOW_OVERRIDE=1000 render_in "$R" GIT_TIMEOUT=1 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
dt=$((SECONDS - t0))
assert_contains "$REPLY" "(slow/branch)" "degraded output shows branch from .git/HEAD"
assert_not_contains "$REPLY" "+1" "degraded output has no untracked count"
assert_not_contains "$REPLY" "~1" "degraded output has no modified count"
[ "$dt" -le 4 ] || { echo "    FAIL: took ${dt}s (expected <= 4s)" >&2; TEST_FAILED=1; }
calls=$(wc -l < "$HANG_LOG" | tr -d ' ')
assert_eq "1" "$calls" "timed-out status does not fall through to legacy git"
slow_count=$(ls "$OMA_STATE_DIR"/gitcache-*.slow 2>/dev/null | wc -l | tr -d ' ')
assert_eq "1" "$slow_count" "slow cooldown marker created"

# Second render within cooldown: instant, does not invoke git
PATH="$HANG_BIN:$PATH" OMA_NOW_OVERRIDE=1030 render_in "$R" GIT_TIMEOUT=1 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
assert_contains "$REPLY" "(slow/branch)" "cooldown serves branch"
calls=$(wc -l < "$HANG_LOG" | tr -d ' ')
assert_eq "1" "$calls" "cooldown did not invoke git"

# Branch switch during cooldown: live .git/HEAD updates immediately without running git
printf 'ref: refs/heads/hotfix/9p\n' > "$R/.git/HEAD"
PATH="$HANG_BIN:$PATH" OMA_NOW_OVERRIDE=1040 render_in "$R" GIT_TIMEOUT=1 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
assert_contains "$REPLY" "(hotfix/9p)" "cooldown reflects live HEAD switch immediately"
calls=$(wc -l < "$HANG_LOG" | tr -d ' ')
assert_eq "1" "$calls" "HEAD switch during cooldown still did not invoke git"

# Restore real branch ref before recovery check
printf 'ref: refs/heads/slow/branch\n' > "$R/.git/HEAD"

# After cooldown expires (1061 - 1000 > 60) with fast git: recovers full stats & removes .slow
OMA_NOW_OVERRIDE=1061 render_in "$R" GIT_TIMEOUT=1 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
assert_contains "$REPLY" "(slow/branch)" "recovered branch"
assert_contains "$REPLY" "+1" "recovered untracked count"
assert_contains "$REPLY" "~1" "recovered modified count"
slow_count=$(ls "$OMA_STATE_DIR"/gitcache-*.slow 2>/dev/null | wc -l | tr -d ' ')
assert_eq "0" "$slow_count" "slow marker removed on recovery"
end_test

start_test "raising GIT_TIMEOUT or setting GIT_TIMEOUT=0 bypasses active slow cooldown"
R="$OMA_TEST_ROOT/raise_repo"; mkrepo "$R" "main"
echo mod >> "$R/f.txt"
HANG_BIN="$OMA_TEST_ROOT/hangbin2"; mkdir -p "$HANG_BIN"
printf '#!/bin/bash\nexec sleep 10\n' > "$HANG_BIN/git"; chmod +x "$HANG_BIN/git"

# Enter cooldown at GIT_TIMEOUT=1
PATH="$HANG_BIN:$PATH" OMA_NOW_OVERRIDE=2000 render_in "$R" GIT_TIMEOUT=1 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
assert_contains "$REPLY" "(main)" "entered cooldown"
assert_not_contains "$REPLY" "~1" "degraded"

# Raising GIT_TIMEOUT=3 during cooldown re-probes immediately (using fast git)
OMA_NOW_OVERRIDE=2010 render_in "$R" GIT_TIMEOUT=3 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
assert_contains "$REPLY" "~1" "raising GIT_TIMEOUT bypassed cooldown and recovered"

# Re-enter cooldown at GIT_TIMEOUT=2, then bypass with GIT_TIMEOUT=0
PATH="$HANG_BIN:$PATH" OMA_NOW_OVERRIDE=3000 render_in "$R" GIT_TIMEOUT=2 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
OMA_NOW_OVERRIDE=3010 render_in "$R" GIT_TIMEOUT=0 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
assert_contains "$REPLY" "~1" "GIT_TIMEOUT=0 bypassed cooldown"
end_test

# ---------------- Partial timeout: status fast, diff hangs ----------------
start_test "partial timeout: fast git status + hanging git diff keeps branch and file counts"
R="$OMA_TEST_ROOT/partial_repo"; mkrepo "$R" "partial-br"
echo mod >> "$R/f.txt"; echo added > "$R/new.txt"
DIFF_HANG="$OMA_TEST_ROOT/diffhang"; mkdir -p "$DIFF_HANG"
cat > "$DIFF_HANG/git" <<EOF
#!/bin/bash
if [ "\${1-}" = "diff" ]; then exec sleep 10; fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$DIFF_HANG/git"

PATH="$DIFF_HANG:$PATH" render_in "$R" GIT_TIMEOUT=1 GIT_CACHE_TTL=10 GIT_SLOW_COOLDOWN=60
assert_contains "$REPLY" "(partial-br)" "branch kept"
assert_contains "$REPLY" "+1" "untracked count kept from status"
assert_contains "$REPLY" "~1" "modified count kept from status"
slow_count=$(ls "$OMA_STATE_DIR"/gitcache-*.slow 2>/dev/null | wc -l | tr -d ' ')
assert_eq "0" "$slow_count" "partial diff timeout does not trigger branch-only cooldown"
end_test

# ---------------- Non-timeout error still uses legacy fallback ----------------
start_test "non-timeout git status error (e.g. missing --no-ahead-behind) falls through to legacy"
R="$OMA_TEST_ROOT/legacy_repo"; mkrepo "$R" "legacy-br"
echo mod >> "$R/f.txt"; echo added > "$R/new.txt"
OLD_GIT="$OMA_TEST_ROOT/oldgit"; mkdir -p "$OLD_GIT"
cat > "$OLD_GIT/git" <<EOF
#!/bin/bash
for a in "\$@"; do
  [ "\$a" = "--no-ahead-behind" ] && exit 129
done
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$OLD_GIT/git"

PATH="$OLD_GIT:$PATH" render_in "$R" GIT_TIMEOUT=2 GIT_CACHE_TTL=0
assert_contains "$REPLY" "(legacy-br)" "legacy branch"
assert_contains "$REPLY" "+1" "legacy added"
assert_contains "$REPLY" "~1" "legacy modified"
end_test

# ---------------- Perl alarm fallback (macOS without timeout/gtimeout) ----------------
start_test "perl alarm fallback enforces timeout when timeout/gtimeout are absent"
REAL_PERL="$(command -v perl 2>/dev/null || true)"
if [ -n "$REAL_PERL" ]; then
  R="$OMA_TEST_ROOT/perl_repo"; mkrepo "$R" "perl-fallback"
  NO_TO_BIN="$OMA_TEST_ROOT/notimeout"; mkdir -p "$NO_TO_BIN"
  ln -s "$BASH_BIN" "$NO_TO_BIN/bash"
  ln -s "$REAL_JQ" "$NO_TO_BIN/jq"
  ln -s "$REAL_PERL" "$NO_TO_BIN/perl"
  ln -s "$(command -v sleep)" "$NO_TO_BIN/sleep"
  ln -s "$(command -v rm)" "$NO_TO_BIN/rm"
  ln -s "$(command -v mkdir)" "$NO_TO_BIN/mkdir"
  ln -s "$(command -v stat)" "$NO_TO_BIN/stat"
  printf '#!/bin/bash\nexec sleep 10\n' > "$NO_TO_BIN/git"; chmod +x "$NO_TO_BIN/git"

  # Verify _oma_find_timeout selects perl
  kind=$(PATH="$NO_TO_BIN" OMA_TEST_LIB_ONLY=1 "$BASH_BIN" -c '. "$1"; _oma_find_timeout; printf "%s" "$_OMA_TIMEOUT_KIND"' _ "$STATUSLINE")
  assert_eq "perl" "$kind" "selected perl fallback"

  # Verify end-to-end render degrades cleanly under perl alarm with empty stderr
  conf="$OMA_TEST_ROOT/perl.conf"
  printf 'THEME=catppuccin\nLAYOUT=pure\nGIT_TIMEOUT=1\nGIT_CACHE_TTL=10\n' > "$conf"
  err=""; rc=0
  err=$(cd "$R" && min_json | PATH="$NO_TO_BIN" OMA_CONF="$conf" "$BASH_BIN" "$STATUSLINE" 2>&1 >"$OMA_TEST_ROOT/perl.out") || rc=$?
  out=$(strip_ansi < "$OMA_TEST_ROOT/perl.out")
  assert_eq "0" "$rc" "perl fallback exit 0"
  assert_eq "" "$err" "perl fallback empty stderr"
  assert_contains "$out" "(perl-fallback)" "perl fallback degraded to HEAD branch"
else
  echo "    (skipped: perl not installed)"
fi
end_test

# ---------------- Windows System32\timeout guard ----------------
start_test "_oma_find_timeout ignores Windows System32/timeout"
FAKE_SYS32="$OMA_TEST_ROOT/Windows/System32"; mkdir -p "$FAKE_SYS32"
printf '#!/bin/sh\nexit 0\n' > "$FAKE_SYS32/timeout"; chmod +x "$FAKE_SYS32/timeout"
bin=$(PATH="$FAKE_SYS32" OMA_TEST_LIB_ONLY=1 "$BASH_BIN" -c '. "$1"; _oma_find_timeout; printf "%s" "$_OMA_TIMEOUT_BIN"' _ "$STATUSLINE")
assert_not_contains "$bin" "System32" "System32 timeout ignored"
end_test

print_summary
