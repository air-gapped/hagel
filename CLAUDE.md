# hagel

Small self-contained programs, each with one model inside, that spend spare CPU so that GPUs are left for big models. Read README.md first.

- Goal: many small containers in a cluster, scaled out and in. More models later: other embedders, speech to text, rerank.
- Speak the APIs people already use: OpenAI's `/v1/embeddings` and `/v1/audio/transcriptions`; rerank as Cohere and Jina.
- Nothing beside the one file: no libraries, no downloads at start, no calls out.
- Tests are in Blood.
- A commit runs the quick tests. Before a branch is joined, run all: `blood test --release`, also when git only moves `main` forward, since no hook runs then.
- After a change to the sums: `blood test --release` compares with known answers. Speed: lock to a named core and say which.
- Blood is young: read `blood guide` and its topics before writing it.
- A trap ends the whole server: check everything in a request before using it.
