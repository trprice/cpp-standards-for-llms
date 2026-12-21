---
name: cpp-verify
description: Build and test a C++ change before calling it done - the normal,
  ASan/UBSan and TSan builds and tests, clang-tidy on changed lines and
  clang-format. Use after any C++ change, before a commit, or when asked to
  run the tests or sanitizers. Not for a repository with its own verify skill
  or script; use that one.
---

# Verify a C++ change

A change is done only when every check passes. Report each result plainly;
if one failed or was skipped, say which and show the failing output.

```sh
V="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/skills/cpp-verify/scripts/cpp_verify.sh
"$V"                  # uncommitted changes, every tree
"$V" -b HEAD~1        # the last commit
"$V" -t build         # one tree, for a quick loop (not a full check)
```

Run it from anywhere in the repository. It builds the trees at once, runs
their tests, then clang-tidy and clang-format on changed lines. Run it in
the background if it may take more than a couple of minutes, and read the
logs it names when a step fails.

- **Settings:** `.cpp-standards.conf` in the repository root names the build
  trees and any tests that must run one tree at a time. Without the file
  the defaults apply. The `cpp-init` skill creates it.
- **Missing trees:** a full check needs every tree. Configure them with the
  repository's own sanitizer option; with the `cpp-init` one:
  `cmake -S . -B build-asan -DSANITIZE=address,undefined` and
  `cmake -S . -B build-tsan -DSANITIZE=thread`.
- **New files:** git must know them, or clang-tidy and clang-format would
  miss them. `git add -N <file>` is enough.
- **TSan in a container:** "incompatible memory layout" means the kernel's
  address randomization is too high for it, not a fault in the code. On the
  host (or CI runner), run `sudo sysctl -w vm.mmap_rnd_bits=28`.
- **Formatting:** if that check fails, run the command it prints, which
  touches only the C++ lines that changed.
- **clang-tidy:** only diagnostics on changed lines count. Leave the rest.

While iterating, build one tree and run only the affected tests, then finish
with the full run and the `cpp-review-cycle` skill.

## Rules

- Don't skip, disable or loosen a test to make it pass. Report a test that
  seems wrong, with why.
- A bug fix needs a test that fails without the fix: check that by
  reverting the fix briefly, or say it wasn't checked.
- If a compiler is killed for lack of memory, rerun with a smaller `-j`.
