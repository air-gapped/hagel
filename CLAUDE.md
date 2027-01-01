# hagel

Small self-contained programs in Blood, each with one model inside, that spend spare CPU so that GPUs are left for big models. Read README.md first, and docs/many-models.md before you add a program.

- Speak the APIs people already use: OpenAI's for embeddings and transcriptions, Cohere's and Jina's for rerank.
- Start and work without internet. Every outgoing TLS connection must verify certificates and accept a mounted CA bundle by environment variable (prefer `SSL_CERT_FILE`).
- Run Blood from the workspace root, or the test paths do not resolve. Tests lie with what they test: in a program's folder, or in `shared/`.
- A commit builds every program and runs the quick tests your change can touch, a merge commit runs all tests. `main` moves only to a commit that has passed. After a rebase, run `sh scripts/hooks.sh check` in your worktree, and move `main` only if it passes. All tests, before each going live and each release, unless they have passed for that very commit: `BLOOD_JOBS=3 blood test --release`. They compare with known answers.
- Checking has a price. On four quiet cores a commit's checks take at most 90 seconds, all tests at most 3 minutes. Over that, make one quicker or take one away before you add another; never raise these two times. All tests run once for a commit, by one agent, who writes the result in its job. A mended fault does not by itself need a test that stays.
- `blood test --release` keeps the checks for overflow, bounds, division, shifts, assert, requires and ensures. Conversions such as `to_u8` wrap silently.
- A trap ends the whole server: check everything in a request before using it.
- Speed: lock the program to a named core and say which. A container started under `taskset` can still see all cores.
- A name says what it does or holds, without a look at the code around it. A comment is only for origin, licence, or why something looks odd when the code cannot say it.
- Say each fact on one page and link to it from the others.
- Blood is young: read `blood guide` and its topics before writing it.
- Use the words in GLOSSARY.md.
- The project lead keeps the working methods in this file true: commands,
  tests, order of steps. Another agent reads the change first.
  Limits, secrets, publishing and the owner's own decisions: only the owner.
