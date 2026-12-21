# C++ standards for LLMs

One set of C++ rules, checks and review steps for every C++ codebase on a
machine, for Claude Code. It started as Kestrel's.

```sh
./install.sh    # links everything below into ~/.claude; safe to run again
```

| Part | What it does |
|---|---|
| `rules/cpp.md` | The rules. Loaded in every session; they say to ignore them outside C++ |
| `skills/cpp-verify` | Builds and tests normally and under the sanitizers, then clang-tidy and clang-format on changed lines |
| `skills/cpp-review-cycle` | Review, fix and re-review by a different model |
| `skills/cpp-init` | Sets a repository up, from templates |
| `agents/cpp-reviewer.md` | The reviewer |

- **Editing:** the links point here, so an edit applies to new sessions at
  once. Run `install.sh` again only after adding a file.
- **A repository's own rules win.** The names start with `cpp-` because a
  personal skill replaces a project's skill of the same name.
- **CI and other machines** don't see `~/.claude`. What must be enforced
  there is committed to each repository; `cpp-init` does that.
- **Needs** Linux (Bash 4.4 or newer and GNU tools), git, CMake, Python 3, clang-tidy and clang-format (with
  `git-clang-format`).

## License

MIT; see [LICENSE](LICENSE).
