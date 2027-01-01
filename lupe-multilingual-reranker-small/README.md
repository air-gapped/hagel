# Lupe Multilingual Reranker Small

Puts documents in order for a query, the best first. Let your search engine find ten, for example with [EmbeddingGemma 2](../embeddinggemma-2/README.md), and let Lupe read each one together with the query. The API is Cohere's and Jina's.

## Start it

```sh
podman run --rm -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/lupe-multilingual-reranker-small:0.1
```

For Kubernetes, memory and settings, see [Run it for real](../docs/run.md).

## Put documents in order

```sh
curl http://127.0.0.1:8080/v1/rerank \
  -d '{"query": "What is the capital of Sweden?",
       "documents": ["Oslo is the capital of Norway.",
                     "Stockholm is the capital of Sweden."],
       "top_n": 1,
       "return_documents": true}'
```

Each result has its `index` in your list, counted from zero, and a `relevance_score` from 0 to 1. The scores only put the documents of one query in order: we have not measured a score below which a document should be dropped.

| Field | What it does |
|---|---|
| `top_n` | how many results you want; all if left out or 0 |
| `return_documents` | `true` gives the texts back |
| `max_tokens_per_doc` | cuts each document, which saves time |

`/rerank` and `/v2/rerank` take the same call. If your client sends the name of a model, it must be `lupe-multilingual-reranker-small`.

## What fits in a call

| | At most |
|---|---|
| One call | 1,000 documents, together 131,072 tokens |
| The query | 256 tokens |
| The query and one document | 512 tokens together, about 400 words of English |

The query counts once for each document. A document that is too long loses its end, and the answer says so in `truncation`. A query that is too long gets status 400.

## How many documents to send

Ten is a good start. With 20 or 30, the result changed for less than two queries in 100 in our first two tests below. Long pages gain more: on a small wiki the right page was among the first five for 44 of 64 queries with 20 documents, 39 with ten and 36 without Lupe.

## How fast it is

The time follows the number of tokens. Measured on 2026-12-31, on four performance cores of an Intel Core Ultra 9 285H.

| | Time |
|---|---:|
| 20 documents of 64 tokens | 0.5 s |
| 20 documents of 128 tokens | 0.8 s |
| 250 full documents | 45 s |

## Where it helps

Most on short documents and on questions and answers, less on Wikipedia. The numbers say for how many queries in 100 the right document came first, when EmbeddingGemma 2 had found ten.

| | Before | With Lupe |
|---|---:|---:|
| Swedish FAQ | 50 | 63 |
| Swedish | 83 | 95 |
| English | 88 | 93 |
| German | 83 | 95 |
| Finnish | 77 | 89 |
| Arabic | 81 | 87 |
| Hindi | 81 | 83 |
| Chinese | 83 | 95 |
| German Wikipedia | 56 | 58 |
| Finnish Wikipedia | 67 | 77 |
| Hindi Wikipedia | 56 | 57 |
| Chinese Wikipedia | 60 | 62 |

The first row is SweFaq with 513 queries, the next seven Belebele with 150 each, and the last four MIRACL with 100 each. Differences of two or three can be chance.

## Where it comes from

The model is Syntriq's, under [Apache 2.0](LICENSE), with its numbers rounded to eight bits. [MODEL](MODEL) names the exact version.

To build the program yourself, see [Build and change it](../docs/build.md).
