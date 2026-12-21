---
name: cpp-init
description: Set up the C++ standards in a repository, new or existing - an
  AGENTS.md, clang-format and clang-tidy settings, sanitizer builds and the
  cpp-verify settings. Use when starting a C++ project, or when a C++
  repository has none of these.
---

# Set up a C++ repository

The templates are in `templates/`, beside this file. **Never overwrite a
file that exists:** read it, add only what is missing, and say
what differs.

| Template | Goes to |
|---|---|
| `AGENTS.md` | `AGENTS.md`: fill in every `<...>`, and delete what doesn't apply |
| `CLAUDE.md` | `CLAUDE.md` |
| `clang-format` | `.clang-format` |
| `clang-tidy` | `.clang-tidy`: replace `PROJECT` with the repository's folder name |
| `cpp-standards.conf` | `.cpp-standards.conf` |
| `Sanitizers.cmake` | `cmake/Sanitizers.cmake`; include it in the top `CMakeLists.txt` after `project()` and before any target or `FetchContent` |

1. Look at what the repository has: build system, tests, C++ standard,
   format settings, CI. Keep its conventions; an existing `.clang-format`
   stays as it is.
2. Add the files. Don't reformat existing code.
3. Add `/build/` and `/build-*/` to `.gitignore`.
4. Configure the three trees (see `cpp-verify`) and run `cpp-verify`. It
   needs at least one test.
5. If the repository has CI, or the user wants it, add jobs for the normal
   and sanitizer builds, clang-tidy and the format check. CI can't see `~/.claude`, so
   whatever it runs must be committed to the repository.
6. Report what was added, what was left alone and what still fails.
