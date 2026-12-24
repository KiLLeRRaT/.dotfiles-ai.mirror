---
name: audit-work-items-before-closing
description: Before a pull request closes its linked Azure DevOps work items, check each item line by line (scope sentences, acceptance criteria, "done when" lists and the docs it cites) against what was actually built and proven, find every leftover, and give each one a home in ADO so nothing disappears behind a Closed item. Use when asked "have we completed all the work in these tasks?", "is it safe to close #1234?", "can I complete this PR and close the tasks?", "what's left on this task?", "audit the tasks before closing", or before completing any PR that has work items linked.
---

# Audit work items before closing

A Closed item is trusted. Nobody reopens old tasks to check they were fully done, so anything an
item describes that wasn't built, and isn't written into another open item, is lost the moment it
closes. Run this before a PR is completed with "Complete associated work items" ticked, or before
anyone closes items by hand. It ends with one of two answers: safe to close, or a short list of
ADO changes that make it safe.

## Ground rules
- **Nothing changes in ADO until Albert says yes.** Steps 1 to 5 are read-only. Show the proposed
  items and edits as a list, then wait.
- **Don't close, reopen or reassign items.** Completing the PR does the closing, and that is
  Albert's click.
- **Only an open ADO item whose text names the work is a home for it.** A line in `docs/todo`, a
  PR description, a code comment or a chat message is not.
- **Leaving work out is fine.** This isn't a judgement on scope. It only makes sure that what was
  left out is tracked.
- Follow the project's work item conventions where it has them (for example
  `docs/ai/work-items.md`): types, titles, parents, tags, iterations, link types, and any
  disclosure line for agent-written text.
- Needs the `ado` MCP. Load its tool schemas with ToolSearch first, because tool names change. If
  it isn't connected, say so and stop: the repo alone can't answer the question.

## Inputs
A PR number or URL, or a list of work item ids, plus the repo checkout. Given only items, find the
PR from their links. Given only a PR, step 1 finds the items.

## 1. Find what will close
- Get the PR with its work item refs. Those linked items are the audit's scope: completing the PR
  transitions them and no others.
- Read the ids mentioned elsewhere too, and say which of them are not linked to the PR:
  ```bash
  git -C <repo> log --format="%h %s%n%b" origin/<target>..origin/<source>
  ```
  A `#id` in a commit message links the commit to that item. It shows on the item as a commit
  link, and didn't change the item's state in EYEIN. Check the repo's settings before assuming
  the same elsewhere, and treat `Fixes #id` wording as a possible close.
- For each item in scope, note its type, state, parent, open children and Successor links. An
  item with open children isn't ready to close, whatever its own text says.
- Anything linked to the PR that the PR doesn't finish goes on the list in step 5 as "unlink".

## 2. Build the checklist
Read each whole item, not its title. One row per claim, and split compound sentences ("wait until
due, take a lock, run in a new scope, record the outcome" is four rows).

- **Description.** Every sentence that says what the item delivers.
- **Acceptance Criteria** field (Stories), the **Done when** list (Tasks), or the expected
  behaviour in the repro steps (Bugs).
- **Comments.** Decisions and added scope get recorded there.
- **Every document on the `Source:` line.** Open the cited ADR, todo or build guide section and
  list what it asks for under this item's heading. This is where leftovers hide: the item's
  criteria can all be met while its sources asked for more.

## 3. Check each row against what was built
Look at the PR's diff, its tests and its docs:
```bash
git -C <repo> diff --stat origin/<target>...origin/<source>
git -C <repo> diff --name-only origin/<target>...origin/<source>
```
Give each row one status, in words:

| Status | Meaning |
| --- | --- |
| Built and proven | Name the proof: a test, a command and its result, or the PR build |
| Built, not proven | The code exists, but nothing has exercised it |
| Not built | Nothing in the diff does it |
| Left out on purpose | The PR or a doc says so |

A test that is skipped, opt-in, or mocks the dependency away is not proof until someone has run it
against the real thing. CI shows it green either way.

Then sweep for leftovers the branch admits to itself:
```bash
rg -n "^\s*- \[ \]" <repo>/docs/todo
rg -n -i "todo|fixme|hack|for now|not yet|until #|temporar|in memory" <changed files>
```
- "Not in this PR", "Left out" and "Later" sections in the PR description and the docs.
- Open decisions ("to decide", "open question") in the todo notes.
- Stand-ins: something held in memory, hard-coded or mocked "until #N". List what doesn't work
  until #N lands (surviving a restart, running on two nodes) and check #N's text says it.

## 4. Find each leftover's home
For every row that isn't "Built and proven":

1. **Search ADO.** Query the parent Feature's children (WIQL, `[System.Parent] = <id>`), then
   search on the leftover's title words.
2. **Open each candidate and read it.** It is a home only if its description or criteria name
   this piece of work. Being about the same topic isn't enough.
3. Record one of:
   - Tracked: `#id (full title)`, and its text mentions it.
   - Right item, wrong text: `#id (full title)` should carry it but doesn't. Propose the line.
   - No home. Propose a new item. Say what you searched, so the "no" can be checked.

For "Built, not proven", first look for a quick proof: an opt-in test to run, a ten-minute check
by hand. Proving it now beats moving it to a later item. Offer it, and write the command for
Albert when it needs something an agent may not run (a database, a server). If it can't be proven
now, it needs a home like any other leftover.

## 5. Report
Lead with the verdict in one sentence: safe to close, or how many things would be lost.

Then one table of the rows that aren't "Built and proven", with full values in every cell (id plus
full title, no abbreviations, no legend):

| Work | Called for in | Status | ADO home |
| --- | --- | --- | --- |
| Email administrators after three failures in a row | `docs/todo/0004-background-services.md` | Not built. The failure count is kept | None found. New Task proposed below |

Sum up the rest in one line ("All seven acceptance criteria on #6348 are built and tested").

Then the proposed changes:
- **New items:** type, title, parent, iteration, tags, links. Unassigned, in their default state.
- **Edits:** the item and the exact line to add or remove.
- **Unlink:** items linked to the PR that it doesn't finish.
- **Quick proofs** on offer.

End with the question in a paragraph of its own, naming each change.

## 6. Apply, after a yes
- **Search again right before creating anything.** A colleague may have added the item since
  step 4.
- New items follow the project's conventions. A Task's description ends with its `Source:` line
  and a "Done when" list.
- For an edit, fetch the item, change only what was agreed, and guard the update with a `test` on
  `/rev`. Keep the rest of the text as it was.
- On each item about to close, add a "Not in this task" list that names where every leftover
  went. Someone reading the closed item then finds them.
- Record "can't start until" as Predecessor and Successor links, not only in prose.
- In the repo, tick each todo line that moved and mark it `(Superseded by ADO #id)`.
- Correct the PR description if it now says something untrue.
- Report what changed: ids, titles and new revisions.

## 7. After the PR completes
Fetch every item from step 1 again, and the ones created or edited in step 6.
- The linked items changed state. Check which state: the option moves an item to its type's next
  one, which may be Resolved rather than Closed.
- Nothing else changed state. Report any surprise straight away.
- List what stays open and what each item waits on.

## Traps
- **All criteria met is not the same as done.** The scope sentences and the cited sources carry
  work the criteria list doesn't.
- **A neighbouring item is not a home** until its text names the leftover.
- **A decision is a leftover too.** "To decide while building" needs to sit on the item that will
  build it.
- **ADO doesn't cascade.** Closing a Task says nothing about its Feature, and closing a parent
  doesn't close its children.
- **Sibling items drift.** When this work changed a rule, other open items may still describe the
  old one. Mention it once, with a count, and leave it to Albert.
