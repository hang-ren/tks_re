#!/usr/bin/env bash
# Append the committed source tree to the GitHub mirror without rewriting its history.
set -euo pipefail

cd "$(dirname "$0")/.."

REMOTE_URL="${REMOTE_URL:-git@github.com:xiaojigugu/tks_re.git}"
REMOTE_BRANCH="${REMOTE_BRANCH:-main}"
CUSTOM_MESSAGE="${1:-}"
SOURCE_HEAD=$(git rev-parse HEAD)
TREE=$(git rev-parse "${SOURCE_HEAD}^{tree}")
SOURCE_SUBJECT=$(git log -1 --format='%h %s' "$SOURCE_HEAD")
MESSAGE="${CUSTOM_MESSAGE:-镜像同步：${SOURCE_SUBJECT}}"
MERGE_MESSAGE="${CUSTOM_MESSAGE:-同步 GitHub main 并恢复本地历史：${SOURCE_HEAD:0:10}}"

MAX_FILE=$((100 * 1024 * 1024))
MAX_PUSH=$((2 * 1024 * 1024 * 1024 - 64 * 1024 * 1024))

if ! git diff-index --quiet HEAD -- || [ -n "$(git ls-files --others --exclude-standard)" ]; then
	echo "✗ 工作区有未提交或未跟踪文件；先提交要同步的内容。" >&2
	git status --short | sed -n '1,20p' >&2
	exit 1
fi

REMOTE_LINE=$(git ls-remote --heads "$REMOTE_URL" "refs/heads/$REMOTE_BRANCH")
REMOTE_TIP=$(printf '%s\n' "$REMOTE_LINE" | awk 'NR == 1 { print $1 }')
REMOTE_TREE=""

if [ -n "$REMOTE_TIP" ]; then
	git fetch --no-tags "$REMOTE_URL" "refs/heads/$REMOTE_BRANCH" >/dev/null
	REMOTE_TIP=$(git rev-parse FETCH_HEAD)
	REMOTE_TREE=$(git rev-parse "${REMOTE_TIP}^{tree}")
	if [ "$REMOTE_TIP" = "$SOURCE_HEAD" ]; then
		git lfs push --all "$REMOTE_URL" "$SOURCE_HEAD"
		echo "✓ GitHub 已包含本地提交 ${SOURCE_HEAD:0:10}。"
		exit 0
	fi
fi

TREE_STATS=$(git ls-tree -r -l "$TREE" | awk -F '\t' '
	{
		split($1, fields, " ")
		size = fields[4] + 0
		total += size
		count++
		if (size > largest) {
			largest = size
			path = $2
		}
	}
	END { printf "%d %d %.0f %s\n", count, largest, total, path }
')
read -r FILE_COUNT LARGEST_FILE TREE_BYTES LARGEST_PATH <<< "$TREE_STATS"
awk -v count="$FILE_COUNT" -v largest="$LARGEST_FILE" -v total="$TREE_BYTES" \
	-v path="$LARGEST_PATH" 'BEGIN {
	printf "  当前树：%d 个文件，%.1f MB；最大文件 %.1f MB（%s）\n",
		count, total / 1048576, largest / 1048576, path
}'

check_snapshot_tree() {
	if [ "$LARGEST_FILE" -gt "$MAX_FILE" ]; then
		echo "✗ 当前树包含超过 GitHub 100 MiB 上限的文件：$LARGEST_PATH" >&2
		exit 1
	fi
	if [ "$TREE_BYTES" -gt "$MAX_PUSH" ]; then
		echo "✗ 当前树超过单次推送安全上限，不能创建快照。" >&2
		exit 1
	fi
}

range_object_stats() {
	git rev-list --objects "$1..$2" \
		| awk '!seen[$1]++ { print $1 }' \
		| git cat-file --batch-check='%(objecttype) %(objectsize)' \
		| awk '
			{
				count++
				total += $2
				if ($1 == "blob") {
					blobs++
					if ($2 > largest_blob) {
						largest_blob = $2
					}
				}
			}
			END { printf "%d %d %.0f %d\n", blobs, largest_blob, total, count }
		'
}

MODE=""
SNAPSHOT_REASON=""

if [ -z "$REMOTE_TIP" ]; then
	check_snapshot_tree
	MODE="initial_snapshot"
elif git merge-base --is-ancestor "$REMOTE_TIP" "$SOURCE_HEAD"; then
	RANGE_STATS=$(range_object_stats "$REMOTE_TIP" "$SOURCE_HEAD")
	read -r RANGE_BLOBS RANGE_MAX_BLOB RANGE_BYTES RANGE_OBJECTS <<< "$RANGE_STATS"
	if [ "$RANGE_MAX_BLOB" -le "$MAX_FILE" ] && [ "$RANGE_BYTES" -le "$MAX_PUSH" ]; then
		MODE="fast_forward"
	else
		check_snapshot_tree
		MODE="append_snapshot"
		SNAPSHOT_REASON="新提交包含超限历史对象（${RANGE_OBJECTS} 个对象，最大 blob ${RANGE_MAX_BLOB} B，合计 ${RANGE_BYTES} B）"
	fi
else
	MATCHING_TREE_COMMIT=$(git log --format='%T %H' "$SOURCE_HEAD" \
		| awk -v tree="$REMOTE_TREE" '$1 == tree { print $2; exit }')
	if [ -z "$MATCHING_TREE_COMMIT" ]; then
		echo "✗ GitHub 与本地历史已分叉，且远端树不对应本地任何历史版本；拒绝覆盖远端。" >&2
		echo "  先人工合并或恢复远端树，再重新运行同步。" >&2
		exit 1
	fi

	RANGE_STATS=$(range_object_stats "$REMOTE_TIP" "$SOURCE_HEAD")
	read -r RANGE_BLOBS RANGE_MAX_BLOB RANGE_BYTES RANGE_OBJECTS <<< "$RANGE_STATS"
	if [ "$RANGE_MAX_BLOB" -le "$MAX_FILE" ] && [ "$RANGE_BYTES" -le "$MAX_PUSH" ]; then
		MODE="restore_history"
	else
		check_snapshot_tree
		MODE="append_snapshot"
		SNAPSHOT_REASON="恢复完整本地提交链会超出 GitHub 限制（${RANGE_OBJECTS} 个对象，最大 blob ${RANGE_MAX_BLOB} B，合计 ${RANGE_BYTES} B）"
	fi
fi

case "$MODE" in
	initial_snapshot)
		echo "  首次发布：创建根快照。"
		;;
	fast_forward)
		echo "  将本地提交链快进到 GitHub（${RANGE_OBJECTS} 个对象，${RANGE_BYTES} B）。"
		;;
	restore_history)
		echo "  恢复远端快照之前的本地提交链，并保留当前远端提交。"
		echo "  本地增量：${RANGE_OBJECTS} 个对象，其中 ${RANGE_BLOBS} 个 blob，${RANGE_BYTES} B。"
		;;
	append_snapshot)
		echo "  ${SNAPSHOT_REASON}"
		echo "  改用以远端提交为父级的树快照；不重写或删除已有记录。"
		;;
esac

if [ "${DRY_RUN:-0}" = "1" ]; then
	echo "✓ DRY_RUN：检查通过；不会创建提交、更新引用或推送。"
	exit 0
fi

case "$MODE" in
	initial_snapshot)
		COMMIT=$(git commit-tree "$TREE" -m "$MESSAGE")
		;;
	fast_forward)
		if [ -n "$CUSTOM_MESSAGE" ]; then
			COMMIT=$(git commit-tree "$TREE" -p "$SOURCE_HEAD" -m "$MESSAGE")
		else
			COMMIT="$SOURCE_HEAD"
		fi
		;;
	restore_history)
		COMMIT=$(git commit-tree "$TREE" -p "$SOURCE_HEAD" -p "$REMOTE_TIP" \
			-m "$MERGE_MESSAGE")
		;;
	append_snapshot)
		COMMIT=$(git commit-tree "$TREE" -p "$REMOTE_TIP" -m "$MESSAGE")
		;;
esac

echo "  上传 ${REMOTE_BRANCH} 历史引用的 Git LFS 对象..."
git lfs push --all "$REMOTE_URL" "$COMMIT"
echo "  推送 ${COMMIT:0:10} 到 ${REMOTE_BRANCH}（仅普通快进推送）..."
git push --progress "$REMOTE_URL" "$COMMIT:refs/heads/$REMOTE_BRANCH"

git update-ref refs/github-snapshot "$COMMIT"
if [ "$MODE" = "restore_history" ] \
		&& [ "$(git symbolic-ref -q HEAD || true)" = "refs/heads/main" ]; then
	if ! git update-ref refs/heads/main "$COMMIT" "$SOURCE_HEAD"; then
		echo "⚠ 远端已更新，但本地 main 在推送期间变化；请检查并快进本地分支。" >&2
	fi
fi
if [ "$REMOTE_URL" = "$(git remote get-url github 2>/dev/null || true)" ]; then
	git update-ref "refs/remotes/github/$REMOTE_BRANCH" "$COMMIT"
fi

echo "✓ GitHub ${REMOTE_BRANCH} = ${COMMIT:0:10}；旧提交保留。"
