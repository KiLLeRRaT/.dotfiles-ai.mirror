---
name: pr-review
description: Review a pull request thoroughly and post inline comments. Use this when asked to review a PR, pull request, or code review on Azure DevOps.
---

## Overview

Perform a thorough code review of a pull request and post inline review comments directly on the PR via the Azure DevOps MCP (`ado`). The user will provide a PR URL or number and you will analyse the changes, run linting and tests, and create comment threads on the PR with actionable feedback.

## Workflow

### 1. Check for the Azure DevOps MCP

Before anything else, verify that the `ado` MCP server is available by attempting to call `repo_get_pull_request_by_id` or another `ado-` prefixed tool.

- **If the MCP is available:** continue to step 2.
- **If the MCP is NOT available:** inform the user:

  > "The Azure DevOps MCP server (`ado`) is not connected. I won't be able to fetch PR details or post inline comments. Would you like me to review the changes locally instead, by diffing your current branch against `origin/master`?"

  Use `ask_user` to confirm. If the user agrees, switch to **local review mode**:
  - Skip step 2 (no PR metadata to fetch).
  - In step 3, diff against `origin/master` instead of the PR target branch.
  - Skip step 6 entirely (no PR comments — just present findings in the conversation).

### 2. Identify the PR

- Parse the PR URL or number from the user's prompt.
- Use `repo_list_repos_by_project` to resolve the repository name to its ID (GUID) if needed.
- Use `repo_get_pull_request_by_id` with the `project`, `repositoryId`, and `pullRequestId` to fetch PR metadata.
- Note the source branch, target branch, title, description, and author.

### 3. Get the diff

- The user should be on the PR's source branch locally. Verify with `git log --oneline` that HEAD matches the PR's last source commit.
- Generate the diff against the target branch (from the PR metadata, or `origin/master` in local review mode):
  ```bash
  git --no-pager diff origin/<target-branch>...HEAD --stat
  git --no-pager diff origin/<target-branch>...HEAD
  ```
- If the diff is very large, review file-by-file using `--stat` to prioritise the most significant changes.

### 4. Run existing quality checks

- Run the project's **linter** on the changed files (e.g. `npx eslint <files>`, `dotnet format --verify-no-changes`, etc.).
- Run the project's **test suite** to establish a baseline and confirm the PR doesn't introduce new failures.
- **Check for new build warnings:**
  1. Build the backend and frontend, capturing warnings:
     - .NET: `dotnet build 2>&1 | grep -i "warning"` — count and record all warnings.
     - TypeScript/Webpack: `npm run build 2>&1 | grep -iE "warning|WARNING"` — count and record all warnings.
  2. Compare against the target branch baseline. If practical, check out the target branch (e.g. `origin/master`), build, count warnings, then switch back and compare. If not practical, rely on the warning messages themselves to identify which are in files touched by the PR.
  3. If the PR introduces **new warnings**, flag each one in the review findings. Suggest fixes where possible.
- Note: only run linters, builds, and tests that already exist in the project. Do not add new ones.

### 5. Review the code

Read the full diff carefully. Focus on issues that **genuinely matter** — do not comment on style, formatting, or trivial matters that a linter would catch.

#### What to look for

**Bugs and logic errors:**
- Off-by-one errors, null/undefined handling, race conditions
- Incorrect boolean logic, missing edge cases
- Wrong default values or fallback behaviour

**Security:**
- See the dedicated Security Scanning section below for the full checklist
- Flag with **⚠️ SECURITY** and severity (Critical / High / Medium / Low)

**Design and maintainability:**
- Significant code duplication that should be extracted
- Missing error handling or swallowed exceptions
- Accessibility issues (missing ARIA roles, keyboard handling)
- API contract issues (wrong HTTP methods, missing validation)
- Mock/test data that could leak into production

**Performance:**
- Unnecessary re-renders, missing memoisation (React)
- N+1 queries, unbounded queries, missing indexes
- Large allocations in hot paths

#### What NOT to comment on

- Formatting and style (Prettier, ESLint handle this)
- Naming preferences that are subjective
- Import ordering
- Changes that are clearly auto-formatted (e.g. trailing comma removal)

### 6. Compose review feedback

For each issue found, prepare a comment with:
- A **bold category label** (e.g. `**Bug:**`, `**Suggestion:**`, `**Accessibility:**`, `**Potential issue:**`, `**⚠️ SECURITY (High):**`)
- A clear explanation of the problem
- A concrete suggestion or code snippet showing the fix
- The exact file path and line range where the issue occurs

### 7. Present findings and ask whether to post comments

Present all findings to the user as a summary (see step 8). Then, **only if running in MCP mode** (not local review mode), **always ask the user** whether they want the comments posted as inline threads on the PR. Do not post comments without explicit confirmation. Use the `ask_user` tool with a question like:

> "Would you like me to post these as inline comments on the PR?"

- If the user says **yes**, proceed to post the comments using `repo_create_pull_request_thread`.
- If the user says **no**, stop here — the review summary in the conversation is sufficient.
- If running in **local review mode**, skip this step entirely — just present the findings in the conversation.

#### Posting comments on Azure DevOps

Use `repo_create_pull_request_thread` with these parameters:
- `project`: The Azure DevOps project name
- `repositoryId`: The repository ID (GUID)
- `pullRequestId`: The PR number
- `content`: The comment markdown text
- `filePath`: Path relative to the repo root, prefixed with `/` (e.g. `/src/components/MyFile.tsx`)
- `rightFileStartLine` / `rightFileEndLine`: Line range in the new (right-side) file
- `rightFileStartOffset` / `rightFileEndOffset`: Set to `1`

### 8. Summarise

After posting all comments, provide the user with a brief summary:
- A table listing each comment (file, line range, category, short description)
- An overall assessment (e.g. "well-structured PR, a few items to address")
- Mention if linting or tests flagged any issues

## Guidelines

- **Be constructive.** Frame feedback as suggestions, not demands. Use phrases like "Consider...", "You could...", "Is this intentional?".
- **Batch comments.** Post all comment threads in parallel where possible for efficiency.
- **Distinguish severity.** Clearly separate blocking issues (bugs, security) from non-blocking suggestions.
- **Don't duplicate linter output.** If the linter already flags something, don't create a PR comment for it.
- **Check for pre-existing failures.** If tests fail, determine whether the failures are pre-existing or introduced by the PR. Only flag PR-introduced failures.
- **Respect project conventions.** Read any `.github/copilot-instructions.md`, `AGENTS.md`, or similar files for project-specific review guidance before reviewing.

## Security Scanning

When reviewing, refactoring, or writing code, always check for OWASP Top 10 vulnerabilities and common security issues relevant to this stack:

- SQL injection (especially raw EF Core queries or string interpolation in SQL)
- XSS (unsanitised user input rendered in React components)
- Broken authentication/authorisation (SALCore/SalCore4/Portal misconfigurations)
- Secrets or credentials hardcoded in source
- Insecure direct object references
- Mass assignment / over-posting in API endpoints

If a risk is detected, flag it with a **⚠️ SECURITY** header and severity
(Critical / High / Medium / Low) before providing code suggestions.
