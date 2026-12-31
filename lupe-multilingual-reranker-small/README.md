# Lupe Multilingual Reranker Small

Use your search engine to find ten passages with [EmbeddingGemma 2](../embeddinggemma-2/README.md) vectors. Give Lupe the question and the passages. It scores each passage against the question and returns the best ones first.

## Use

Start the image. [The front page](../README.md#start) has more on starting.

```sh
podman run --rm --read-only --memory 1024m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/lupe-multilingual-reranker-small:0.1
curl http://127.0.0.1:8080/v1/rerank -H 'Content-Type: application/json' \
  -d '{"query":"What is the capital of Sweden?","documents":["Oslo is the capital of Norway.","Stockholm is the capital of Sweden."],"top_n":1,"return_documents":true}'
```

The same POST works at `/rerank` and `/v2/rerank`. Use the local server as the client's base address. The optional `model` is `lupe-multilingual-reranker-small`.

Send a nonempty string as `query` and a nonempty list as `documents`. Each document is a string or an object with a `text` string. Lupe refuses the call if any text begins with `data:image/` (in any case) or a document has a non-null `image`, `image_url` or `images` field.

Set `top_n` to the number of results you want. Omit it or send zero for all. Set `return_documents` to `true` to get the original texts back (default `false`). To cap each passage, set `max_tokens_per_doc` to a positive integer.

Scores are sigmoid values from 0 to 1. They put the passages of one question in order. We have not measured a score below which a passage should be dropped. Ties keep the caller's order. Each result carries its original zero-based index. `usage` counts all scored pairs, even when only some results are returned.

## Limits

| Limit | Per call |
|---|---:|
| Request body | 20 MB (20,000,000 bytes) |
| Documents | 1,000 |
| Combined tokens across scored pairs, including the repeated query and special tokens | 131,072 |
| Query | 256 tokens |
| Query and passage together, including three special tokens | 512 tokens |

Shorten a query over 256 tokens. Split a call that exceeds the document or total token limit. A passage that runs past the pair limit or the requested `max_tokens_per_doc` loses its end. If any passages are cut, the reply includes `truncation.documents`, `truncation.max_tokens_per_doc` (the effective passage allowance) and `truncation.max_pair_tokens`. Empty document text is valid.

Short calls get ahead of long ones when many wait. A call is short if its body is at most 4,096 bytes, it has at most eight documents, and their estimated total paired work is at most 512. The estimate uses JSON string bytes, caps each passage at the requested limit or 512, and adds the query bytes and three special tokens to each pair. With two or more workers, long calls leave a worker free for short ones. With one thread, long calls can be turned away while many short ones come. `/health` and `/metrics` answer while the model works. Metrics include total documents and tokens scored.

## How many passages and how long?

Ten is a good start. We tried 10, 20 and 30 passages.
In the Swedish FAQ (513 questions), the right passage came first 63.7, 64.3 and 65.1 times per 100.
For Swedish passages (150 questions), the rates were 94.7, 95.3 and 94.7 per 100.
On a small wiki with long pages, 20 put the right page in the top five for 44 of 64 questions, up from 39 with ten and 36 without Lupe.

We timed loopback HTTP on four performance cores of an Intel Core Ultra 9 285H. Time tracks the token count.
For 56 real lists of ten search hits, the median was 0.5 s, nine in ten took under 0.8 s and the slowest took 1.2 s.
Twenty passages cut to 128 tokens each took 1.0 s, or 0.55 s at 64. A full-size call of 128,000 tokens took 51 s.

## Where it helps

The largest gains are on short passages and questions and answers. On Wikipedia search they are small.
We used EmbeddingGemma 2 vectors to search and let the eight-bit model put the first ten hits in order. The table says for how many questions of 100 the right passage came first.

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

Differences of two or three can be chance. Lupe can only reorder the passages it receives. It matters whether the search found the right passage and where the answer lies in it.

## Build

Nobody publishes this model at eight bits, so make the file first: `scripts/models.sh lupe-multilingual-reranker-small` gets two files from the maker, runs [the converter](converter/README.md) and writes `models/lupe-multilingual-reranker-small-Q8_0.gguf`. The build checks its SHA-256 sum and puts the model inside one executable. Run these commands from the workspace root with Blood 0.0.28, clang and a musl sysroot.

```sh
BLOOD_MUSL_SYSROOT=/path/to/musl ./build.sh lupe-multilingual-reranker-small
dist/lupe-multilingual-reranker-small
```
