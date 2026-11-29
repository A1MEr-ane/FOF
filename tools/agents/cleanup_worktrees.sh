#!/bin/bash
# 清理已合并任务的 worktree，防止磁盘被历史 worktree 占满（每个约 800M）。
# 规则：分支已合并进 main，且 worktree 里没有未提交的已跟踪改动 → 先把被忽略的截图/报告
# 收回主仓库（shots/、reports/inbox/），再 `git worktree remove --force`。
# 未合并或有改动的 worktree 不动，只列出来。
# 用法：tools/agents/cleanup_worktrees.sh          实际清理
#       tools/agents/cleanup_worktrees.sh --dry    只列出会清理什么
# 自动触发：主仓库 .git/hooks/post-merge（合并到 main 后）和 run_queue.sh 结尾。
set -u
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 1
ROOT=$(git rev-parse --path-format=absolute --git-common-dir | sed 's|/\.git$||')
cd "$ROOT" || exit 1
DRY=0; [ "${1:-}" = "--dry" ] && DRY=1
removed=0; kept=0
while IFS=$'\t' read -r wt br; do
  [ "$wt" = "$ROOT" ] && continue
  [ -d "$wt" ] || continue
  if [ -z "$br" ]; then echo "保留（分离 HEAD）：$wt"; kept=$((kept+1)); continue; fi
  if ! git merge-base --is-ancestor "$br" main 2>/dev/null; then
    echo "保留（未合并）：$wt [$br]"; kept=$((kept+1)); continue
  fi
  dirty=$(git -C "$wt" status --porcelain --untracked-files=no 2>/dev/null | grep -v ' project\.godot$' | wc -l | tr -d ' ')
  if [ "$dirty" != 0 ]; then echo "保留（有 $dirty 处未提交改动）：$wt [$br]"; kept=$((kept+1)); continue; fi
  if [ $DRY = 1 ]; then echo "将清理：$wt [$br]"; removed=$((removed+1)); continue; fi
  for d in shots reports/inbox; do
    [ -d "$wt/$d" ] && mkdir -p "$ROOT/$d" && rsync -a --ignore-existing "$wt/$d/" "$ROOT/$d/"
  done
  if git worktree remove --force "$wt"; then echo "已清理：$wt [$br]"; removed=$((removed+1)); else echo "清理失败：$wt"; fi
done < <(git worktree list --porcelain | awk '/^worktree /{w=substr($0,10)} /^branch /{b=substr($0,8); sub("refs/heads/","",b)} /^detached/{b=""} /^$/{print w"\t"b; w=""; b=""} END{if(w!="")print w"\t"b}')
git worktree prune
echo "worktree 清理：清理 $removed 个，保留 $kept 个"
