#!/bin/bash
# 清理超过保留期的固件 Release（连同 tag）以及历史 Workflow Run。
# 默认保留 3 天，可通过第一个参数或 KEEP_DAYS 环境变量覆盖。
set -euo pipefail

KEEP_DAYS="${1:-${KEEP_DAYS:-3}}"
REPO="${GH_REPO:-${GITHUB_REPOSITORY:-}}"

if [ -z "$REPO" ]; then
	echo "!! clean-old-releases: GH_REPO / GITHUB_REPOSITORY is empty"
	exit 1
fi
if [ "${GH_TOKEN:-${GITHUB_TOKEN:-}}" = "" ]; then
	echo "!! clean-old-releases: GH_TOKEN / GITHUB_TOKEN is empty"
	exit 1
fi

CUTOFF=$(date -u -d "${KEEP_DAYS} days ago" +%s)
echo "clean-old-releases: keeping ${KEEP_DAYS} days in ${REPO} (cutoff: $(date -u -d "@${CUTOFF}" +%Y-%m-%dT%H:%M:%SZ))"

# 1) 固件 Release：超过保留期的删除 Release 并清理对应 tag
gh release list --repo "$REPO" --limit 1000 --json tagName,createdAt \
	--jq '.[] | [.tagName, .createdAt] | @tsv' |
while IFS=$'\t' read -r TAG CREATED; do
	[ -n "$TAG" ] || continue
	CREATED_TS=$(date -u -d "$CREATED" +%s)
	if [ "$CREATED_TS" -lt "$CUTOFF" ]; then
		echo "Deleting release: $TAG ($CREATED)"
		gh release delete "$TAG" --repo "$REPO" --cleanup-tag --yes ||
			echo "warning: failed to delete release $TAG"
	else
		echo "Keeping release: $TAG ($CREATED)"
	fi
done

# 2) Workflow Run：超过保留期的运行记录一并清理，避免 Actions 页面无限堆积
gh run list --repo "$REPO" --limit 1000 --json databaseId,createdAt \
	--jq '.[] | [.databaseId, .createdAt] | @tsv' |
while IFS=$'\t' read -r RUN_ID CREATED; do
	[ -n "$RUN_ID" ] || continue
	CREATED_TS=$(date -u -d "$CREATED" +%s)
	if [ "$CREATED_TS" -lt "$CUTOFF" ]; then
		echo "Deleting workflow run: $RUN_ID ($CREATED)"
		gh api -X DELETE "repos/$REPO/actions/runs/$RUN_ID" >/dev/null 2>&1 ||
			echo "warning: failed to delete workflow run $RUN_ID"
	fi
done

echo "clean-old-releases: done"
