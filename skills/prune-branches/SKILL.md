---
name: prune-branches
description: Delete the user's stale local Git branches and worktrees in the current repository - branches whose pull request was merged, review checkouts with none of the user's commits, and the worktrees of those branches or that nothing uses. Use whenever the user asks to clean up, prune, or remove merged branches, branches without their commits, review branches, or unused or stale worktrees.
---

# prune-branches

Clean up the local branches and worktrees of the current repository.
The user asked for this cleanup often, with the same rules each time:

- Delete branches whose pull request (PR) was merged.
- Delete branches with none of the user's commits. These are mostly review checkouts such as `pr-123`.
- Remove the worktrees of those branches, and worktrees that nothing uses.
- Keep everything that holds unmerged work of the user's.

Invoking the skill is the request to delete.
Do not ask before deleting what the rules mark DELETE, REMOVE or PRUNE.
Ask only about the rows marked ASK, after the rest is done.

## Step 1: Take the inventory

Run `scripts/inventory.sh` from this skill's directory, the one that holds this SKILL.md.
Call it by its absolute path, and keep the root of the repository to clean up as the working directory:

```bash
<this skill's directory>/scripts/inventory.sh
```

It fetches with `--prune`, and prints one tab-separated line per item: `ACTION KIND NAME DETAIL`.
It takes about 20 seconds, because it asks GitHub about each branch that holds the user's commits.

- "Your commits" means commits authored with `git config user.email`. Set `MY_EMAILS=a@x,b@y` to count more addresses.
- A branch counts as merged when `git cherry` finds every commit in the default branch, or when its PR merged and the branch tip is in the PR's head commit. PRs are squash-merged, so `git branch --merged` misses most of them.

| Action | Meaning |
|---|---|
| DELETE branch | Merged, or none of the user's commits. A worktree path in DETAIL means that worktree goes too. |
| REMOVE worktree | Detached, clean, unused, and its HEAD has no commit of the user's that is on no branch. |
| PRUNE worktree | Its directory is gone. Only Git's record is left. |
| KEEP | An open PR, the user's unmerged commits with no PR, the default branch, or a locked or in-use worktree. |
| ASK | The script cannot decide. See step 2. |

## Step 2: Settle the ASK rows you can

Check each ASK row yourself before asking the user:

- **Merged PR, but commits outside its head:** compare `git log --format=%s origin/main..<branch>` with `gh pr view <n> --json commits --jq '.commits[].messageHeadline'`. Branches stacked on a merged PR, or rebased before the merge, often look like this. Delete the branch if each commit of the user's landed in the default branch.
- **PR closed without merging:** the work may have moved into another PR, as when a stack is folded into one. Look for the commit subjects in the default branch with `git log origin/main --grep`. If they all landed, delete it. Otherwise ask.
- **Upstream gone, no PR:** ask.
- **Uncommitted changes in a worktree:** list the changes with `git -C <path> status --short`, and ask.

Also keep any worktree this session made and still needs.

## Step 3: Delete

Run these in order, from the main worktree.

1. If a branch to delete is checked out in the main worktree, switch to the default branch with `git switch main`. Do this only when `git status --porcelain` is empty. If it is not empty, keep the branch and say so.
2. Remove the worktree of each branch to delete, and each REMOVE worktree, with `git worktree remove <path>`. Never pass `--force`. If it refuses, keep the worktree and its branch, and report why.
3. Run `git worktree prune`.
4. Delete the branches in one `git branch -D <b1> <b2> ...`. `-D` is needed because squash-merged branches do not look merged to Git. Keep its output: each line gives the branch's last commit, as in `Deleted branch foo (was 1a2b3c4d).`.
5. If the default branch is only behind its remote, fast-forward it. Use `git merge --ff-only` if it is checked out, or `git branch -f main origin/main` if it is not.

Never delete remote branches. GitHub deletes them when a PR merges.
Never delete a branch with unmerged commits of the user's, unless the user said so for that branch.

## Step 4: Report

Write in plain English, and group the items by reason:

- **Deleted, PR merged:** each branch with its PR number.
- **Deleted, none of your commits:** the branches, in one line.
- **Worktrees removed:** each path, and why it was safe, such as "no uncommitted changes".
- **Kept:** each branch with its reason, such as its open PR number.
- Say that any branch can be restored with `git branch <name> <sha>`, using the commit from the `git branch -D` output.

End with the ASK items you could not settle, as one question that names each branch or worktree.
