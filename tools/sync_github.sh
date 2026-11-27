#!/usr/bin/env bash
# sync_github.sh — 把「已提交的当前树」打成单提交快照，强推到 GitHub 镜像。
#
# 为什么不用普通 git push：
#   完整历史里有多个 >100MB 的文件（game/docs/runs/full_story_20261117/actions.jsonl
#   1.05GB、tools/ghidra_12.1.4.zip 543MB、source/真三国群侠传.rar 475MB、
#   source/*.JVG 等），GitHub 收完包后会以 GH001 拒收；而且历史 + 工作区合计
#   远超单次 push 的 2GB 上限。GitHub 上只保留「最新一棵树」的单提交历史，
#   完整历史留在本地与 gitee（origin）。
#
# 用法：
#   tools/sync_github.sh                 # 默认提交信息 = 快照：<HEAD 短哈希 + 标题>
#   tools/sync_github.sh "自定义说明"     # 自定义提交信息
#   DRY_RUN=1 tools/sync_github.sh       # 只做预检，不推送
#
# 环境变量：
#   REMOTE_URL   覆盖推送地址（默认 git@github.com:xiaojigugu/tks_re.git）
#   DRY_RUN=1    只预检
#   SKIP_SIZE_CHECK=1  跳过体积预检（不建议）
set -euo pipefail

cd "$(dirname "$0")/.."

REMOTE_URL="${REMOTE_URL:-git@github.com:xiaojigugu/tks_re.git}"
MSG="${1:-快照：$(git log -1 --format='%h %s')}"

MAX_FILE=$((100 * 1024 * 1024))          # GitHub 单文件硬限 100MB
MAX_PUSH=$((2 * 1024 * 1024 * 1024 - 64 * 1024 * 1024))  # 单次 push 上限 2GB，留余量

# --- 1. 快照只取「已提交的树」 ---------------------------------------------
if ! git diff-index --quiet HEAD -- || [ -n "$(git ls-files --others --exclude-standard)" ]; then
  echo "✗ 工作区有未提交/未跟踪的改动，先 commit 再同步（快照只取 HEAD 的树）。" >&2
  git status --short | sed -n '1,10p' >&2
  exit 1
fi

TREE=$(git rev-parse HEAD^{tree})
SHORT="${TREE:0:8}"

# --- 2. 与「远端实际 tip」比对，没变化就跳过 ---------------------------------
# 只看本地 refs/github-snapshot 会误判（例如上次推送失败或只跑了 DRY_RUN），
# 所以以远端 main 的实际 SHA 为准：远端 tip == 本地记录的快照 且 树相同才算同步。
LAST_COMMIT=$(git rev-parse -q --verify refs/github-snapshot 2>/dev/null || true)
LAST_TREE=$(git rev-parse -q --verify refs/github-snapshot^{tree} 2>/dev/null || true)
REMOTE_TIP=$(git ls-remote "$REMOTE_URL" refs/heads/main 2>/dev/null | awk '{print $1}' || true)
if [ -n "$REMOTE_TIP" ] && [ "$REMOTE_TIP" = "$LAST_COMMIT" ] \
   && [ -n "$LAST_TREE" ] && [ "$LAST_TREE" = "$TREE" ]; then
  echo "✓ 远端已是最新树（${SHORT}），无需同步。"
  exit 0
fi

# --- 3. 体积预检 -------------------------------------------------------------
# 单次 awk 遍历同时统计总量/文件数/最大文件（用 sort|head 会在 pipefail 下 SIGPIPE）。
STATS=$(git ls-tree -r -l "$TREE" | awk '
  { s += $4; n++; if ($4 + 0 > m) { m = $4 + 0; line = $0 } }
  END { print s; print n; print m; print line }')
TOTAL=$(printf '%s\n' "$STATS" | sed -n 1p)
FILES=$(printf '%s\n' "$STATS" | sed -n 2p)
LARGEST=$(printf '%s\n' "$STATS" | sed -n 3p)
LARGEST_LINE=$(printf '%s\n' "$STATS" | sed -n 4p)
LARGEST_PATH=$(printf '%s\n' "$LARGEST_LINE" | cut -f2)

printf '  文件数 %s，合计 %.1f MB，最大文件 %.1f MB（%s）\n' \
  "$FILES" "$(echo "scale=2; $TOTAL/1048576" | bc)" \
  "$(echo "scale=2; $LARGEST/1048576" | bc)" "$LARGEST_PATH"

if [ "${SKIP_SIZE_CHECK:-0}" != "1" ]; then
  if [ "$LARGEST" -gt "$MAX_FILE" ]; then
    echo "✗ 有文件超过 GitHub 的 100MB 单文件上限：$LARGEST_PATH" >&2
    echo "  请先把它移出版本库（或改用 LFS），再重跑本脚本。" >&2
    exit 1
  fi
  if [ "$TOTAL" -gt "$MAX_PUSH" ]; then
    echo "✗ 本次要推 $(echo "scale=1; $TOTAL/1073741824" | bc) GB，超过单次 push 2GB 上限。" >&2
    echo "  需要分两段推（先推不含大素材的树，再推全量）。" >&2
    exit 1
  fi
fi

# --- 4. 造无父提交并推送 ----------------------------------------------------
# 注意：macOS 自带 bash 3.2 不识别多字节变量边界，$VAR 后面紧跟中文/全角符号
# 时必须写成 ${VAR}。
COMMIT=$(git commit-tree "$TREE" -m "$MSG")
echo "  快照提交 ${COMMIT:0:10} — $MSG"

if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "✓ DRY_RUN：预检通过，未推送。将执行："
  echo "  git push -f $REMOTE_URL ${COMMIT:0:10}:refs/heads/main"
  exit 0
fi

echo "  推送到 $REMOTE_URL ..."
git push -f --progress "$REMOTE_URL" "$COMMIT:refs/heads/main"

# 推送成功后才记录快照，避免 DRY_RUN/失败时留下“看起来已同步”的假状态。
git update-ref refs/github-snapshot "$COMMIT"
echo "✓ 已同步：GitHub main = ${COMMIT:0:10}（树 ${SHORT}）"
