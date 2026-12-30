# Lupe Multilingual Reranker Small

Give Lupe a question and the passages a search found. It scores each passage against the question and returns the best ones first. A good starting point is the ten passages returned by [EmbeddingGemma 2](../embeddinggemma-2/README.md).

## Build and run

Nobody publishes this model at eight bits, so make the file first: get two files from the maker and run [the converter](converter/README.md). It takes seconds and writes `models/lupe-multilingual-reranker-small-Q8_0.gguf`. The build checks its SHA-256 sum and puts the model inside one executable. Run these commands from the workspace root with Blood 0.0.27, clang and a musl sysroot.

```sh
BLOOD_MUSL_SYSROOT=/path/to/musl ./build.sh lupe-multilingual-reranker-small
dist/lupe-multilingual-reranker-small &
curl http://127.0.0.1:8080/v1/rerank -H 'Content-Type: application/json' \
  -d '{"query":"What is the capital of Sweden?","documents":["Oslo is the capital of Norway.","Stockholm is the capital of Sweden."],"top_n":1,"return_documents":true}'
```

The same POST works at `/rerank` and `/v2/rerank`. Use the local server as the client's base address and `lupe-multilingual-reranker-small` as the model. The JSON accepts `model` (optional), `query`, `documents` (strings or objects with a `text` field), `top_n`, `return_documents`, and `max_tokens_per_doc`. Omit `top_n` or send zero for all results. Document echoes are off by default. When requested they contain the original text. The scores are sigmoid values from 0 to 1, equal scores keep the caller's order, and each result carries its original zero-based index. `usage` counts all scored pairs, even when only some results are returned.

## Limits

| Limit | Per call |
|---|---:|
| Request body | 20 MB (20,000,000 bytes) |
| Documents | 1,000 |
| Combined tokens across scored pairs, including the repeated query and special tokens | 131,072 |
| Query | 256 tokens |
| Query and passage together, including three special tokens | 512 tokens |

Shorten a query over 256 tokens. Split a call that exceeds the document or total token limit. A passage that runs past the pair limit or the requested `max_tokens_per_doc` loses its end. If any passages are cut, the reply includes `truncation.documents`, `truncation.max_tokens_per_doc` (the effective passage allowance) and `truncation.max_pair_tokens`. Empty document text is valid.

A call is short if its body is at most 4,096 bytes, it has at most eight documents, and their estimated total paired work is at most 512. The estimate uses JSON string bytes, caps each passage at the requested limit or 512, and adds the query bytes and three special tokens to each pair. With two or more workers, long calls leave a worker free for short ones. `/health` and `/metrics` answer while the model works. Metrics include total documents and tokens scored.

## Where it helps

The largest gains are on short passages and questions and answers. On Wikipedia search they are small.
We took the first ten passages EmbeddingGemma 2 found and let the eight-bit model put them in order. The table says for how many questions of 100 the right passage came first.

| Questions | Asked | Before | With Lupe |
|---|---:|---:|---:|
| Swedish FAQ (SweFaq) | 513 | 50 | 63 |
| Swedish passages (Belebele, as are the next six) | 150 | 83 | 95 |
| English | 150 | 88 | 93 |
| German | 150 | 83 | 95 |
| Finnish | 150 | 77 | 89 |
| Arabic | 150 | 81 | 87 |
| Hindi | 150 | 81 | 83 |
| Chinese | 150 | 83 | 95 |
| German Wikipedia (MIRACL, as are the next three) | 100 | 56 | 58 |
| Finnish Wikipedia | 100 | 67 | 77 |
| Hindi Wikipedia | 100 | 56 | 57 |
| Chinese Wikipedia | 100 | 60 | 62 |

Differences of two or three can be chance. Lupe can only reorder the passages it receives. Retrieval recall and the location of relevant text within each passage still matter.
