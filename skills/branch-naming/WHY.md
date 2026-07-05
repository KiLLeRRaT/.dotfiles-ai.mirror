# Why this skill exists

Identified while working on **dotfiles-ai** (this repo — Claude Code global
config).

The branch-naming convention used to live in the always-loaded global
`CLAUDE.md`, but it's only needed when actually creating/naming a branch —
rare relative to the number of prompts/sessions. Paying the token cost of
restating the full convention on every single turn wasn't worth it.

Moving it into an on-demand skill means it only enters context when relevant.
`CLAUDE.md` now just keeps a one-line pointer, and `new-worktree-branch`
(which also needs this convention) references this skill instead of
duplicating the rules.
