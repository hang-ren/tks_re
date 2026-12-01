#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TEMP_ROOT=$(mktemp -d)
PROJECT="$TEMP_ROOT/project"
REMOTE="$TEMP_ROOT/github.git"

cleanup() {
	rm -rf "$TEMP_ROOT"
}
trap cleanup EXIT

mkdir -p "$PROJECT/tools"
cp "$ROOT/tools/sync_github.sh" "$PROJECT/tools/sync_github.sh"
chmod +x "$PROJECT/tools/sync_github.sh"

git -C "$PROJECT" init --initial-branch=main >/dev/null
git -C "$PROJECT" config user.name "Sync Test"
git -C "$PROJECT" config user.email "sync-test@example.invalid"
printf 'base\n' > "$PROJECT/README.md"
git -C "$PROJECT" add README.md tools/sync_github.sh
git -C "$PROJECT" commit -m "base" >/dev/null

git init --bare --initial-branch=main "$REMOTE" >/dev/null
DRY_RUN=1 REMOTE_URL="$REMOTE" "$PROJECT/tools/sync_github.sh" >/dev/null
test -z "$(git --git-dir="$REMOTE" rev-parse -q --verify refs/heads/main 2>/dev/null || true)"
test -z "$(git -C "$PROJECT" rev-parse -q --verify refs/github-snapshot 2>/dev/null || true)"
REMOTE_URL="$REMOTE" "$PROJECT/tools/sync_github.sh" >/dev/null
INITIAL=$(git --git-dir="$REMOTE" rev-parse refs/heads/main)
INITIAL_PARENTS=$(git --git-dir="$REMOTE" show -s --format='%P' "$INITIAL")
test -z "$INITIAL_PARENTS"

printf 'second\n' >> "$PROJECT/README.md"
git -C "$PROJECT" add README.md
git -C "$PROJECT" commit -m "second source commit" >/dev/null
REMOTE_URL="$REMOTE" "$PROJECT/tools/sync_github.sh" >/dev/null
RESTORED=$(git --git-dir="$REMOTE" rev-parse refs/heads/main)
git --git-dir="$REMOTE" merge-base --is-ancestor "$INITIAL" "$RESTORED"
PARENT_COUNT=$(git --git-dir="$REMOTE" show -s --format='%P' "$RESTORED" | awk '{ print NF }')
test "$PARENT_COUNT" -eq 2
test "$(git -C "$PROJECT" rev-parse HEAD)" = "$RESTORED"

printf 'third\n' >> "$PROJECT/README.md"
git -C "$PROJECT" add README.md
git -C "$PROJECT" commit -m "third source commit" >/dev/null
REMOTE_URL="$REMOTE" "$PROJECT/tools/sync_github.sh" >/dev/null
LATEST=$(git --git-dir="$REMOTE" rev-parse refs/heads/main)
git --git-dir="$REMOTE" merge-base --is-ancestor "$RESTORED" "$LATEST"
test "$(git -C "$PROJECT" rev-parse HEAD)" = "$LATEST"

printf 'push limit check\n' > "$PROJECT/push-limit.txt"
git -C "$PROJECT" add push-limit.txt
git -C "$PROJECT" commit -m "push limit check" >/dev/null
REMOTE_BEFORE_LIMIT_CHECK=$(git --git-dir="$REMOTE" rev-parse refs/heads/main)
if MAX_PUSH=1 REMOTE_URL="$REMOTE" "$PROJECT/tools/sync_github.sh" \
		>"$TEMP_ROOT/push-limit.log" 2>&1; then
	echo "✗ expected oversized push range to be rejected without a snapshot" >&2
	exit 1
fi
grep -q "不会用快照跳过提交记录" "$TEMP_ROOT/push-limit.log"
test "$(git --git-dir="$REMOTE" rev-parse refs/heads/main)" = "$REMOTE_BEFORE_LIMIT_CHECK"

CLONE="$TEMP_ROOT/remote-writer"
git clone "$REMOTE" "$CLONE" >/dev/null 2>&1
git -C "$CLONE" config user.name "Remote Writer"
git -C "$CLONE" config user.email "remote-writer@example.invalid"
printf 'remote-only\n' >> "$CLONE/README.md"
git -C "$CLONE" add README.md
git -C "$CLONE" commit -m "remote-only change" >/dev/null
git -C "$CLONE" push origin main >/dev/null
REMOTE_DIVERGED=$(git --git-dir="$REMOTE" rev-parse refs/heads/main)

if REMOTE_URL="$REMOTE" "$PROJECT/tools/sync_github.sh" >"$TEMP_ROOT/diverged.log" 2>&1; then
	echo "✗ expected divergent remote history to be rejected" >&2
	exit 1
fi
grep -q "拒绝覆盖远端" "$TEMP_ROOT/diverged.log"
test "$(git --git-dir="$REMOTE" rev-parse refs/heads/main)" = "$REMOTE_DIVERGED"

echo "SYNC_GITHUB PASS append_history=1 merge_recovery=1 push_limit_guard=1 divergence_guard=1"
