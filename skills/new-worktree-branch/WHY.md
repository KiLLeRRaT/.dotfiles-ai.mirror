# Why this skill exists

Identified while working on **KR.MyKr.Portal** (the MyKR landing-portal repo).

We needed to build and test the "runtime-editable portal tile content" feature
without disturbing other in-progress work in the main checkout. The setup —
branch off master into a sibling worktree following Albert's naming spec — has
several easy-to-botch details:

- The branch-naming convention (`type/yyyymmdd_initials_feature-name`) and the
  "don't create `feature/` if `Feature/` exists" casing rule.
- Branching off the *committed* base, not the dirty tree, so uncommitted work
  in the original checkout isn't dragged along.
- The non-obvious gotcha that `node_modules` is gitignored and therefore absent
  in a fresh worktree, which silently breaks any build/typecheck until it's
  symlinked or reinstalled.

Formalizing it makes spinning up an isolated workspace a one-liner and keeps the
conventions consistent.
