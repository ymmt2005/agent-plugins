#!/usr/bin/env bash
# inventory.sh: list the local branches and worktrees of the current Git
# repository, each with a suggested action and the reason for it.
# It changes nothing except running `git fetch --prune` and fetching the
# heads of merged pull requests.
#
# Output: one tab-separated line per item:
#   ACTION  KIND  NAME  DETAIL
# ACTION is DELETE, REMOVE, PRUNE, KEEP, or ASK.
#
# Environment:
#   REMOTE     the remote to compare against (default: origin)
#   MY_EMAILS  extra author emails that count as yours, comma-separated
set -uo pipefail

remote=${REMOTE:-origin}
git rev-parse --git-dir >/dev/null || exit 1
git fetch --prune --quiet "$remote" || echo "WARN	fetch	$remote	git fetch failed; results may be stale" >&2

default=$(git symbolic-ref --short "refs/remotes/$remote/HEAD" 2>/dev/null)
default=${default#"$remote/"}
[ -n "$default" ] || default=main
base="$remote/$default"

emails=$(git config user.email)
[ -n "${MY_EMAILS:-}" ] && emails="$emails,$MY_EMAILS"
emails_re=$(echo "$emails" | tr ',' '\n' | sed '/^$/d; s/[.[\*^$]/\\&/g; s/.*/^&$/' | paste -sd'|')

have_gh=1
gh auth status >/dev/null 2>&1 || have_gh=0
[ $have_gh = 1 ] || echo "WARN	gh	-	gh is not logged in; merged pull requests cannot be detected" >&2

main_wt=$(git worktree list --porcelain | awk 'NR==1{print $2}')

# The working directories of running processes, to tell whether a worktree is in use.
cwds=$(lsof -a -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')
if [ -z "$cwds" ] && [ -d /proc ]; then
  cwds=$(for p in /proc/[0-9]*; do readlink "$p/cwd" 2>/dev/null; done)
fi
in_use() { printf '%s\n' "$cwds" | awk -v p="$1" '$0 == p || index($0, p "/") == 1 {f = 1} END {exit !f}'; }
dirty() { git -C "$1" status --porcelain 2>/dev/null | wc -l; }

# Parse the worktrees: path, HEAD, branch (or "detached"), locked, prunable.
declare -A wt_of_branch
wt_records=()
while IFS= read -r rec; do
  wt_records+=("$rec")
  path=$(echo "$rec" | cut -f1); br=$(echo "$rec" | cut -f3)
  [ "$br" != detached ] && wt_of_branch[$br]=$path
done < <(git worktree list --porcelain | awk '
  /^worktree /{p=substr($0,10); h=""; b="detached"; l=0; pr=0}
  /^HEAD /{h=$2}
  /^branch /{b=substr($2,12)}
  /^locked/{l=1}
  /^prunable/{pr=1}
  /^$/{print p "\t" h "\t" b "\t" l "\t" pr}')

pr_for() { # $1 = head branch name -> JSON of the newest PR, or empty
  [ $have_gh = 1 ] || return 0
  gh pr list --head "$1" --state all --limit 1 \
    --json number,state,headRefOid,author --jq '.[0] // empty' 2>/dev/null
}

# Branches.
for b in $(git for-each-ref --format='%(refname:short)' refs/heads/); do
  wt=${wt_of_branch[$b]:-}
  note=""
  [ -n "$wt" ] && note=" worktree=$wt"
  if [ "$b" = "$default" ]; then
    behind=$(git rev-list --count "$b..$base"); ahead=$(git rev-list --count "$base..$b")
    if [ "$behind" -gt 0 ] && [ "$ahead" = 0 ]; then
      echo "KEEP	branch	$b	default branch; $behind behind $base with no local commits, so it can be fast-forwarded$note"
    else
      echo "KEEP	branch	$b	default branch; ahead=$ahead behind=$behind$note"
    fi
    continue
  fi

  ahead=$(git rev-list --count "$base..$b")
  mine=$(git log --format=%ae "$base..$b" | grep -cE "$emails_re")
  upstream=$(git for-each-ref --format='%(upstream:short)' "refs/heads/$b")
  track=$(git for-each-ref --format='%(upstream:track)' "refs/heads/$b")
  # The PR's head branch is the upstream's name, unless there is no upstream
  # or the branch was started from the default branch and still tracks it.
  head_name=${upstream#*/}
  { [ -z "$upstream" ] || [ "$head_name" = "$default" ]; } && head_name=$b

  action=""; why=""
  if [ "$mine" = 0 ]; then
    action=DELETE; why="none of your commits (ahead=$ahead)"
  elif [ -z "$(git cherry "$base" "$b" | grep '^+')" ]; then
    action=DELETE; why="every commit is already in $base"
  else
    pr=$(pr_for "$head_name")
    if [ -z "$pr" ]; then
      if [ "$track" = "[gone]" ]; then
        action=ASK; why="$mine commit(s) of yours not in $base; no PR, and $upstream is gone"
      else
        action=KEEP; why="$mine commit(s) of yours not in $base; no PR"
      fi
    else
      n=$(echo "$pr" | jq -r .number); st=$(echo "$pr" | jq -r .state)
      oid=$(echo "$pr" | jq -r .headRefOid); who=$(echo "$pr" | jq -r .author.login)
      case $st in
        OPEN) action=KEEP; why="PR #$n is open (by $who)" ;;
        MERGED)
          git cat-file -e "$oid^{commit}" 2>/dev/null || git fetch -q "$remote" "refs/pull/$n/head" 2>/dev/null
          if git merge-base --is-ancestor "$b" "$oid" 2>/dev/null; then
            action=DELETE; why="PR #$n merged; the branch tip is in the merged PR head"
          else
            action=ASK; why="PR #$n merged, but the branch has commits that are not in the PR head ${oid:0:10}: compare them"
          fi ;;
        CLOSED) action=ASK; why="$mine commit(s) of yours; PR #$n was closed without merging" ;;
      esac
    fi
  fi

  if [ -n "$wt" ] && [ "$action" = DELETE ]; then
    d=$(dirty "$wt")
    if [ "$d" -gt 0 ]; then action=ASK; why="$why; but its worktree has $d uncommitted change(s)"
    elif [ "$wt" != "$main_wt" ] && in_use "$wt"; then action=ASK; why="$why; but a process is using its worktree"
    elif [ "$wt" = "$main_wt" ]; then why="$why; checked out in the main worktree, so switch to $default first"
    fi
  fi
  echo "$action	branch	$b	$why$note"
done

# Worktrees that are not on a branch, or whose directory is gone.
for rec in "${wt_records[@]}"; do
  IFS=$'\t' read -r path head br locked prunable <<<"$rec"
  [ "$path" = "$main_wt" ] && continue
  if [ "$prunable" = 1 ]; then echo "PRUNE	worktree	$path	directory is gone"; continue; fi
  [ "$br" = detached ] || continue
  if [ "$locked" = 1 ]; then echo "KEEP	worktree	$path	locked"; continue; fi
  if in_use "$path"; then echo "KEEP	worktree	$path	detached; a process is using it"; continue; fi
  d=$(dirty "$path")
  if [ "$d" -gt 0 ]; then echo "ASK	worktree	$path	detached; $d uncommitted change(s)"; continue; fi
  lost=$(git log --format=%ae "$head" --not --branches --remotes 2>/dev/null | grep -cE "$emails_re")
  if [ "$lost" -gt 0 ]; then echo "ASK	worktree	$path	detached at ${head:0:10}; $lost commit(s) of yours on no branch"; continue; fi
  echo "REMOVE	worktree	$path	detached at ${head:0:10}; clean"
done
