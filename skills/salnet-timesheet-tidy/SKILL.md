---
name: salnet-timesheet-tidy
description: Tidy Albert's open SALNet timesheet days - list unfinished days, entries with no task and gaps; suggest tasks from Recall and from where colleagues booked the same work; update after confirmation; flag short days (under 8h); finish days on approval. Use when asked to "sort out my timesheets", "fill in my tasks", "close my open days", "what entries have no task", or similar.
---

# SALNet timesheet tidy

Albert is SALNet resourceId **403**. Always pass `resourceId: 403` to
`list_timesheet_entries`; without it the call returns the whole company.

## 1. Gather

1. `list_unfinished_timesheet_days`.
2. `list_timesheet_entries` (resourceId 403, the open range, pageSize 200).
   Output is large: it gets saved to a file, so filter it with `jq`
   (`select(.taskId == null)`).
3. `get_timesheet_day` for each open day: `gaps`, `entriesWithoutTask`,
   `overlappingEntries`, `workedHours`, `targetHours`.

## 2. Work out a task for each untasked entry

Try these in order:

1. **Recall** - `list_recall_activities` for the day: calendar events (with
   attendees), Meet calls, emails, Drive edits, commits. Best source for
   meetings and gaps. If it returns 409 "Recall is not connected", retry
   later in the session; it has come back after failing once.
2. **Colleagues** - when the details name a person ("call with Nik",
   "with Khoa"), find them with `list_employees` (jq by name) and list their
   entries that day; use the task they booked the same call to.
3. **Meetings with unknown attendees** - `list_timesheet_entries` by
   `customerId` for that day and look for overlapping entries.
4. **Search** - `list_tasks` with `search` and `customerId`. Check the
   project is active (`get_project`) and the task accepts time.
   `summarise_timesheet_hours` (groupBy project,task) shows the tasks Albert
   usually books to.

## 3. Present

One table only. **Never a key/legend of abbreviations.** Columns:

`# | Entry | Date | Hrs | Cust | Details | Suggested task | Type | Change`

- Suggested task = customer code + full task name.
- Type = Support (project type SUP) or Project (PRJ).
- Change = whether the customer would change (e.g. SAD -> SIT).
- Mark uncertain ones with `?`.

Then work through the uncertain ones one by one.

## 4. Update

- Clear, same-customer: update without asking.
- **Customer change: show it first and wait for Albert's OK.**
- `update_timesheet_entry` replaces the whole record: `get_timesheet_entry`
  first, then send customerId, taskId, startTime, endTime, offSite and
  details unchanged (exact original details string).
- Gaps: `create_timesheet_entry` with an `idempotencyKey`, after
  confirmation. Personal/non-work = SAL (16) task 25 SALPER.
- Afterwards re-list entries and confirm zero with no task.

## 5. Short-day check (mandatory before finishing)

Before asking to finish, call `get_timesheet_day` for every day to be
finished and show a table of **every day where workedHours < 8**
(or below targetHours):

`Date | Worked | Target | Short by`

Ask Albert to confirm each short day explicitly. Finish only the days he
confirms. Never bundle a short day into a blanket "finish all" without
listing it first, even if he has said "yes, finish them".

## 6. Finish

`finish_timesheet_day` per confirmed day (parallel is fine). Report
weekly worked/billable totals from the responses. Finished entries are
locked until `reopen_timesheet_day`.

## Style

Concise. Tables, not prose. No trailing summaries beyond what changed and
what's next.
