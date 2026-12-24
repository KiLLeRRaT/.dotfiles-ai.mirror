# Why this skill exists

Identified on 2026-12-22 while working on **EYEIN.Portal** (the Eye Institute portal), on the
background job framework.

PR 69383 was green and about to close two Tasks: #6348 (Build the background job framework) and
#6349 (Add a test harness for background jobs). Before completing it, Albert asked whether all the
work in those tasks was really done, because once they showed as Closed nothing would bring the
missing parts back. The same day, on another item, he had put the rule plainly: "If something is
closed we should trust that it's handled because nobody is going to open old tasks and see if they
were fully done."

## What the check found

Every acceptance criterion on both tasks was met. The gaps were all somewhere else:

- **In the documents the task cited.** The todo and the build guide asked for an email to
  administrators after three failures in a row, and for `TemplateFormat` to read the new time zone
  setting. Neither was in the task's own criteria, neither was built, and both lived only as
  unticked lines in `docs/todo`. A search found no ADO item for either.
- **Built but never run.** The Postgres advisory lock had no automated test and had never touched
  a database, yet the task's criteria named it.
- **Consequences of a stand-in.** Job runs were held in memory until a later task added the
  tables. That later task didn't say what was unsafe until then, or list the follow-ups the build
  had turned up.
- **An open decision** (whether "Run now" is refused when jobs are switched off) that sat on no
  item at all.

## What came of it

Two new Tasks (#6590, #6591), lines added to three existing items (#6482, #6351, #6348), and the
lock proven the same afternoon with five opt-in tests against the dev database instead of being
moved to a later task. The PR then closed exactly the two tasks it was linked to, and a re-fetch
confirmed nothing else had changed state.

## Why a skill is worth it

The steps are simple, but each is easy to skip and none of them fails loudly:

- reading the cited sources as well as the criteria list;
- treating a skipped or mocked test as unproven;
- opening a candidate item to see whether its text really mentions the leftover, instead of
  trusting its title;
- searching ADO again just before creating anything;
- checking which items the PR is actually linked to, and looking again after it completes.

Every PR that closes work items needs the same pass, on every project tracked in ADO.
