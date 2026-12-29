---
name: hunt-bugs
description: Hunt for correctness bugs in a code change in three stages, the bug-hunter agent, the attack-refuter agent on the hunter's "Attacks that failed" and "Unconfirmed", and the bug-verifier agent on every finding, then judge which of the bugs that hold are worth fixing. Use whenever the user asks to hunt bugs, bug-check, or find bugs in a commit range, branch, PR or uncommitted change, and after each implementation step in place of a lone bug-hunter run. Not for maintainability (code-quality-reviewer) or design (architect-reviewer).
---

# Hunt bugs

One bug hunter reaches many bugs and then talks itself out of some of them: it lists them under "Attacks that failed" with an argument that sounds safe but is wrong.
A second agent that starts fresh and attacks only that list overturns many of those arguments.
A third agent then checks every finding, because the first two also report bugs that are false or not worth fixing.
Then you decide which of the bugs that hold are worth fixing.

**Change no code until step 5 is done.**
This covers the code-quality-reviewer's findings too.
The hunter's bugs are unchecked claims, and some are false or not worth fixing.
An edit also changes the code that the later agents are reading, so their verdicts no longer match it.

## Use the project's own version first

This file can run even in a repo that has its own version of the skill.
Look for `.claude/skills/hunt-bugs/SKILL.md` under the root of the repo you review (`git rev-parse --show-toplevel`).
If it exists and is not this file, read it and follow it instead of the rest of this file: it holds rules this one cannot know, such as which tests are safe to run there.

## How to launch the agents

The stages below name four agents: `bug-hunter`, `attack-refuter`, `bug-verifier` and `code-quality-reviewer`.
A plugin adds its name as a prefix, so an agent may be listed as `ymmt:bug-hunter`.
Launch the listed agent, whichever form its name has.

Some coding agents cannot load agents from a plugin.
If an agent is not listed, launch a general-purpose subagent in its place, and start its prompt with this:
"Read `<path>` and follow it as your instructions. Ignore the block between the `---` lines at its top. Do not edit the code under review."
The path is the absolute path of `../../agents/<agent name>.md`, relative to the directory that holds this SKILL.md.
Check that the file exists before you launch.
Use a new subagent for each stage, because each one must start without the reasoning of the others.
If you cannot launch subagents at all, tell the user and stop: one context that plays all the stages defeats the purpose.

## Split a stage to go faster

You may run several agents of the same kind at once, each on its own part of the stage's work.
Split when the work is large enough that one agent would take long or skim: a large change, or a long list of claims or reports.
Keep a small change or a short list with one agent, and use at most four agents of one kind at a time.

- Give every agent the whole brief, then name its part.
  The parts together cover the whole stage.
- Split the hunt by area of interest, as stage 1 describes, and the later stages by claim or report, each given to one agent.
- Say nothing about where you expect bugs: that would be a hint.
- Give each agent its own scratchpad directory, so that their probes do not collide.
- Launch the agents of one kind in a single message, so that they run at the same time.
- When an agent fails or leaves part of its work undone, launch a new one for that part.
  Never report a part as covered when no agent finished it.

The stages keep their order: a claim is refuted only after a hunter made it, and a bug is verified only after the agents that feed the verifiers have reported.

## 1. Write the brief

Every stage gets the same brief, which names these:

- **What to review**: a commit range in a worktree (`<base>..HEAD`), a PR's head commit, or the uncommitted diff, with the untracked files.
  For a PR, check out its head in a detached worktree so the agents read the code as it is.
- **Where the intent is**: the commit messages, the PR body (on GitHub, `gh pr view <n> --json body`), a linked issue, the design doc.
- **What to follow**: the project's instructions (CLAUDE.md, AGENTS.md or CONTRIBUTING.md, and the references they name, such as a list of common pitfalls).
- **What to skip**: generated files, vendored code and lock files.
  Find the generated ones by their "DO NOT EDIT" headers, by `linguist-generated` in `.gitattributes`, and in the project's instructions, and name their patterns in the brief.
  Still review generated files that run in production as they are, such as database migrations: they may be fixed by hand.
- **Constraints**: the worktree stays unedited, and probe files go in a scratchpad directory you name.
  Say which tests may run, with the exact command.
  Work this out before you launch an agent, from the project's instructions, its task runner and CI config, and the setup code of the tests:
  - The agents run in parallel, so leave out tests that share state between runs, such as containers, fixed ports or one database.
  - Leave out tests that reach a real external system: a shared or cloud database, a paid API, a model.
    Check what such a test does when its settings are missing: some skip, and others fall back to a shared system.
  - Name the packages or files to leave out, and the variables that must stay unset.
  - When you cannot tell what a test touches, leave it out.
    If that leaves no test, say that the agents may only build, lint, and run their own probes.

The brief carries no conclusions: no suspected bugs, no "this part is fine", no hints.
A hint anchors the agent on your view, and an independent read is the point of running it.

## 2. Stage 1: bug-hunter

Launch the `bug-hunter` agent with the brief, in the background.

To split this stage, split it by area of interest, never by files: every hunter reads the whole change and attacks it from its own area.
Choose the areas yourself for each change, from what it does and what it relies on, such as "concurrency and cancellation", "the wire format and old clients" or "SQL and migrations".

**The last hunter's area is always "everything except the areas named for the other hunters"**, followed by the list of those areas.
Named areas alone miss the bugs that fit none of them, so never replace this hunter with one more named area, even when the named areas seem to cover the change.

Name an area as a topic, never as a suspicion: "retries", not "the retry may send twice".
Tell each hunter with a named area that others cover the rest, and that it should still report a bug outside its area when it comes across one.

For a step of your own work, launch the `code-quality-reviewer` agent with the same brief at the same time; it covers a different job.
Its findings skip the next two stages, except its one-line bug notes, which go to the verifier with the other bugs.

## 3. Stage 2: attack-refuter

When a hunter reports, do not fix or report its bugs yet, even an obvious one.
Your next action is to launch the refuter, or the verifier when this stage is skipped.

With several hunters, start on each one's lists as soon as it reports, without waiting for the others.

Copy the hunter's **Attacks that failed** and **Unconfirmed** sections verbatim.
Launch the `attack-refuter` agent with the brief and those lists.
Leave out the rest of the hunter's report, so the refuter judges each claim on its own.
If both lists are empty, skip this stage.
To split a long list, keep the claims about the same code together.

## 4. Stage 3: bug-verifier

The first two stages find many real bugs, and also some that are false or not worth fixing.
An independent verifier filters those out.

Wait until every agent that feeds the verifier has reported: all the hunters, all the refuters, unless you skipped them, and the code-quality-reviewer, when it runs.
Then collect their Blocking and Should fix bugs and the code-quality-reviewer's bug notes, each once, in one list.
When two agents report the same bug, keep the version with the stronger trigger or proof.
Give each an id, and copy each report's file, line, trigger and claimed effect as the agent wrote them.
Launch the `bug-verifier` agent with the brief and that list.
To split a long list, give each report to one verifier, and keep reports about the same code or the same cause together.
Leave out your own view of which reports hold.
For a PR, also give it the maintainers' decisions from its resolved review threads, such as "by design" answers (on GitHub, `gh api graphql` on `reviewThreads`), quoted as they wrote them: a report that a maintainer already declined is not a bug for this change.
Give these to the verifier only, never to the first two stages, which must judge the code without them.

## 5. Ask "so what?"

REAL means that the bug exists, not that you must fix it.
The verifier leans toward REAL: it keeps a bug with a small fix even when the trigger is unlikely.
It also judges each report alone, while you know what the change is for and see all the reports together.
So decide for each REAL bug whether it is worth fixing.

**Security and data come first.**
Never dismiss a security hole, a leak of one user's or tenant's data to another, or lost or corrupted data only because it is unlikely or costly to fix.

For every REAL bug, answer these before you fix or report it:

- **So what if it happens?**
  Name who is hurt and how, such as a user who loses data or a task that never ends.
  An extra retry or an odd log line usually hurts nobody.
- **How likely is it, and does it recover?**
  A rare failure that is visible and that a retry repairs matters little.
- **What does the fix cost?**
  Look for the simplest fix before you answer, and do not stop at the first one you think of or the one the report proposes.
  Try removing the code that causes the bug, refusing the input, reordering two steps, or reusing an existing helper.
  Judge the cost of the simplest fix you found, and name that fix when you call it too costly.
  A small fix can be worth it for a small bug.
  If even the simplest fix adds a state, a lock, a setting or a new mechanism, it needs a serious effect to justify it.
- **Does the fix belong in this change?**
  An old gap that the change does not make worse, or a cause that another PR already handles, usually does not.

Then decide: worth fixing or not, and at which severity.
The verifier's severity is input, not the answer.

## 6. Report

- Report the REAL bugs worth fixing as **Blocking** or **Should fix**, each with its file and line, trigger, effect and fix, and which stage found it.
  For a step of your own work, fix only these.
- List the REAL bugs not worth fixing in one line each, with your answer to "so what?" and the simplest fix if its cost was the reason, so the user can overrule it.
- List the TRIVIAL ones in one line each, with the verifier's reason, so the user can overrule it.
  Leave out the ones that a maintainer already declined.
- Leave out the FALSE ones, but say how many there were.
- Add the hunters' **Unconfirmed** items that no refuter triggered or showed false, and say which parts the hunters said got less attention.
- If you split a stage, say how many agents of each kind ran.
- For a step of your own work, add the code-quality-reviewer's findings in their own section.
- Before you act on a Blocking bug, read the code it points at and check the trigger yourself.
