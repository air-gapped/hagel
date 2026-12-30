# hagel

Small self-contained programs, each with one model inside, that spend spare CPU so that GPUs are left for big models. Read README.md first.

- Goal: many small containers in a cluster, scaled out and in. More models later: other embedders, speech to text, rerank.
- Speak the APIs people already use: OpenAI's `/v1/embeddings` and `/v1/audio/transcriptions`; rerank as Cohere and Jina.
- Start and work without internet. Every outgoing TLS connection must verify certificates and accept a mounted CA bundle by environment variable (prefer `SSL_CERT_FILE`).
- Tests and fixtures are in `embeddinggemma-2/tests/`. Run Blood from the workspace root so the test paths resolve.
- A commit runs the quick tests. Before a branch is joined, run all with `BLOOD_JOBS=3 blood test --release`, also when git only moves `main` forward, since no hook runs then.
- Three test jobs leave the slow-reader tests enough processor time to finish within 30 seconds while sound and video tests run.
- `blood test --release` keeps the checks for overflow, bounds, division, shifts, assert, requires and ensures; conversions such as `to_u8` wrap silently in both builds (tried with Blood 0.0.26, 2026-12-30).
- After a change to the sums: `BLOOD_JOBS=3 blood test --release` compares with known answers. Speed: lock to a named core and say which.
- Blood is young: read `blood guide` and its topics before writing it.
- A trap ends the whole server: check everything in a request before using it.
