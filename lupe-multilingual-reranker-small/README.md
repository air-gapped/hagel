# Lupe Multilingual Reranker Small

Find documents with your search engine, for example with [EmbeddingGemma 2](../embeddinggemma-2/README.md). Give Lupe the query, often a question, and the documents. It reads each document together with the query and returns the best ones first.

## Use

[The front page](../README.md#start) has more on starting.

    podman run --rm --read-only --memory 1024m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/lupe-multilingual-reranker-small:0.1
    curl http://127.0.0.1:8080/v1/rerank \
      -d '{"query":"What is the capital of Sweden?","documents":["Oslo is the capital of Norway.","Stockholm is the capital of Sweden."],"top_n":1,"return_documents":true}'

The same call works at `/rerank` and `/v2/rerank`.

| Field | Values |
|---|---|
| `query` | what to judge the documents against |
| `documents` | a list of texts, or of objects with a `text` |
| `top_n` | how many results you want. All if left out or 0 |
| `return_documents` | `true` to get the texts back. Default `false` |
| `max_tokens_per_doc` | cuts each document at so many tokens |
| `model` | `lupe-multilingual-reranker-small`, or left out |

Each result has its `index` in your list, from zero, and a `relevance_score` from 0 to 1. The scores put the documents of one query in order. We have not measured a score below which a document should be dropped. Lupe takes no pictures.

## Limits

[The front page](../README.md#limits) says what a caller gets when a limit is reached.

| What | Limit |
|---|---:|
| One call | 20 MB, 1,000 documents and 131,072 tokens, the query counted once for each document |
| The query | 256 tokens |
| Query and document together | 512 tokens, three of them the model's own marks |
| Calls waiting | 32, and 16 more for short ones |
| Time in the queue | 30 seconds for short calls, 120 for long |
| Answers | 64 MB together |
| Open connections | 256 |

A document that is too long loses its end. The answer then has `truncation`, with how many were cut and at what length. A query that is too long gets status 400.

A call is short with at most eight documents and 4,096 bytes, if query and documents together come to little work.

## How many documents?

Ten is a good start. On the first two rows of the table below, 20 or 30 documents changed the result by less than two queries of 100. On a small wiki with long pages 20 helped: the right page was in the top five for 44 of 64 queries, against 39 with ten and 36 without Lupe.

The time follows the number of tokens. Measured 2026-12-31 on four performance cores of an Intel Core Ultra 9 285H, three tries each but one of the last:

| Call | Time |
|---|---:|
| 20 documents cut to 64 tokens | 0.5 s |
| 20 documents cut to 128 tokens | 0.8 s |
| 250 full documents, 128,000 tokens | 45 s |

## Where it helps

Most on short documents and on questions and answers, less on Wikipedia. The table says for how many queries of 100 the right document came first, when EmbeddingGemma 2 found ten and Lupe put them in order.

| Queries | Asked | Before | With Lupe |
|---|---:|---:|---:|
| Swedish FAQ (SweFaq) | 513 | 50 | 63 |
| Swedish (Belebele, as are the next six) | 150 | 83 | 95 |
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

Differences of two or three can be chance. Lupe can only reorder what the search found.

## Build

[The front page](../README.md#build) has the steps. `scripts/models.sh` makes the eight-bit file from the maker's own. See the [model note](MODEL).
