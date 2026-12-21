# C++ standards

These apply only when working on a C++ codebase; ignore them otherwise.

**The repository's own rules win.** Read its `AGENTS.md` or `CLAUDE.md`
first. Where it has its own version of a rule, check or skill below, use
that one instead of the one here, not both. If a C++ repository has none
of its own, offer to run the `cpp-init` skill.

## Code

- **Errors:** never ignore a returned error. Use the codebase's own error
  type; in new C++23 code prefer `std::expected` for recoverable failures
  and keep exceptions for programming errors.
- **Ownership:** no raw owning pointers and no C-style casts. Match the
  naming and style of the file you are in; `.clang-format` sets the layout.
- **Threads:** before sharing state between threads, find out which thread
  owns it, and write down any new thread or lock where the design is
  documented.
- **Tests:** every change comes with tests. A bug fix gets a test that
  fails without the fix.
- **Docs** change with the code they describe.

## Checks before a change is done

All must pass before a change is called done or offered for commit. Skip
one only when told to for that change, and say so. The `cpp-verify` skill
runs 1–4; the `cpp-review-cycle` skill runs 5.

1. The normal build and all its tests.
2. The ASan/UBSan and TSan builds and their tests.
3. clang-tidy with no diagnostics on changed lines.
4. clang-format on changed lines.
5. A review by a different model that starts with no context. Fix what it
   finds and have it review again, until it reports nothing important.
   It covers every change: code, config, scripts and docs. Asking for a
   change is a standing request for it; no further go-ahead is needed.

Checks 3 and 4 look only at changed lines. Don't reformat or clean up code
the change doesn't touch.

Report each check and each finding plainly, including what failed, was
skipped or was left open. Commit or push only when asked.

## Secrets

- Never print, log, commit or paste keys, tokens, passwords or account
  details. Don't open credential files; read only the non-secret settings
  you need.
- Keep machine paths and personal information out of a public repository.
- Never point tests at a real database or a live service.
