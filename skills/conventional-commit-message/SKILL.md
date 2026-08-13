---
name: conventional-commit-message
description: Create a conventional commit message, do create a commit
---

1. Check if there are release notes for the current repository. Check formats like CHANGES.md, or
   docs/release-notes/ etc to see if there is a standard.
1. If there is a standard for release notes, prompt a yes no prompt asking the user if they want to create new release
   notes, also look at what you think the version should be, and prompt them to confirm that's the
version that they want to create for the release notes.
1. If there is no standard, just say to the user that you found no release notes, continuing with the commit message.
1. Create a commit message. See if we are using conventional commits for the repo, or another
   standard.  If there is another standard, stick to that standard.  If there is no standard, then
use conventional commit as the default. Do NOT create a commit, just output the conventional
   commit message.  Make sure never to output 'co-authored by' type of garbage.
1. Above the commit message, output git add commands to stage the relevant files.
1. Ask the user if they want to create a commit with the message, or separate commits if needed to
   follow the standard. If they say yes, then create the commit(s) with the message(s). If they say
no, then just output the message(s) and say that you will not create a commit. Make sure to handle
all the unstaged files correctly, make sure to very clearly prompt which files will be included in
which commits.  Ask the user if they want to stage anything, or to proceed without staging and act
accordingly.  Always list all the files that will be part of the commit so that the user can see and
confirm that that's correct.

