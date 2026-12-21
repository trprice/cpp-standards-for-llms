---
name: cpp-review-cycle
description: Review, fix and re-review a C++ change with a different model in
  a fresh context (the cpp-reviewer subagent). Run after every change to a C++
  codebase, once its checks pass, before calling the change done or offering
  to commit. Not for a repository with its own review skill; use that one.
---

# Review, fix, review

Every change gets this, without being asked: code, config, scripts and
docs. The reviewer starts with no context, so it sees the change as a
newcomer would.

**The reviewer** is the `cpp-reviewer` subagent, on Sonnet. It must run on a
different model from the one that made the change: if you are Sonnet, start
it with the Agent tool's `model` set to Opus. If the person you're working
for names a model, use that one.

1. **Run the checks first** (`cpp-verify`), so the review isn't spent on
   what they catch.
2. **Start the reviewer.** Give it only:
   - the `git diff` command for the change (`git diff HEAD` for uncommitted
     work, `git diff <base>..HEAD` for commits; before the first commit,
     `git add -N .` and `git diff $(git hash-object -t tree /dev/null)`),
     and the new files
     `git status --short` lists;
   - one or two lines on what the change is for.

   Don't give it your reasoning, your doubts or a summary of the code:
   that's the context it must not have.
3. **Check each finding against the code.** Fix the real ones, with a test
   where a test could have caught it. Note each rejected finding and why.
4. **Re-review.** Send the same reviewer what was fixed, where, and what was
   rejected and why. If it can't be messaged, start a new reviewer with the
   diff plus that list. If the fixes were large (new functions, a changed
   design), also start a new reviewer on the whole diff.
5. **Stop** when a round has no important findings. After 3 rounds, stop and
   report what's still open.
6. **Run the checks again** after the last fix.
7. **Report** each finding: fixed, rejected (why) or open. Name the model
   and the rounds, e.g. "Sonnet, 2 rounds: 3 fixed, 1 rejected".

Skip only when told to for this change, and say it was skipped.
