# Why this skill exists

Sandfield evaluates every new tool, service or library against ISO 27001 supplier controls
(A.5.19–A.5.23) before use. The evaluations live in the Google Drive folder "Software
Evaluations" and follow the template "~[Supplier] / [Tool] Evaluation - [Date]".

Writing them by hand is slow, and recent AI-assisted ones (Cursor, LiteLLM, ExcelDataReader) mixed
cited facts with uncited assertions and recommendations. Albert wanted a repeatable way to draft
one from a few URLs where **nothing is made up**: every fact cited with a verbatim quote, and
anything uncertain visibly flagged so the reviewer knows exactly what to check.

Output is Markdown in `~/sandfield.isms/software-evaluations/`; Albert reviews and imports it into
Google Drive himself.

Identified 2026-11-18 while working in `~/sandfield.isms/software-evaluations` (Sandfield ISMS
policy repo), after reviewing the template and the Gitleaks, LiteLLM, Cursor and ExcelDataReader
evaluations.
