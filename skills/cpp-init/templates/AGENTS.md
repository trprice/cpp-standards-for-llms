# Working on <project>

Rules for anyone changing this repository, people and AI agents alike.

## The project

- <what it is>. C++<standard>, CMake, <test framework>.
- <where the design is described, and what to read before changing it>

## Build and test

```sh
cmake -S . -B build && cmake --build build -j
ctest --test-dir build --output-on-failure
```

Sanitizer trees: `build-asan` (`-DSANITIZE=address,undefined`) and
`build-tsan` (`-DSANITIZE=thread`).

## Code

- **Errors:** <the error type, and when exceptions are allowed>. Never
  ignore a returned error.
- **Threads:** <which thread owns what>
- <rules only this project has: number types, external APIs, licences>
- No raw owning pointers, no C-style casts. `.clang-format` sets the layout.
- Every change comes with tests; a bug fix gets one that fails without the
  fix. Docs change with the code.

## Checks before a change is done

1. The normal build and its tests.
2. The ASan/UBSan and TSan builds and their tests.
3. clang-tidy with no diagnostics on changed lines.
4. clang-format on changed lines.
5. A review by a different model that starts with no context, repeated
   until it reports nothing important.

## Secrets

Never print, log or commit keys, tokens, passwords or account details.
Never point tests at a real database or a live service.
