# Why this skill exists

Identified on 2026-12-21 while tidying Albert's SALNet timesheets (no code
project; run from ~ via the SALNet MCP server).

That session cleared 12 open days and 51 untasked entries. The parts that
recur and are easy to get wrong:

- `list_timesheet_entries` without resourceId returns the whole company.
- `update_timesheet_entry` replaces the whole record; omitted fields clear.
- The best evidence for a task is Recall (calendar/Meet) and where the
  colleague in the same meeting booked their time.
- Albert wants full customer code + task name inline (no legend), a
  Support/Project column, and confirmation before any customer change.
- Albert asked for a mandatory under-8-hour flag before finishing days: in
  that session 7, 11 and 18 Dec (6.9h, 7.6h, 7.6h) were finished without
  being called out.
