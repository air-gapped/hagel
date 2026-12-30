# hagel

One model, one file, one job. A hagel is a single program for Linux x86-64 with its model inside: no libraries, no plugins, no files beside it, no GPU. Start as many as you have CPU to spare.

*Hagel* is Swedish for hail: small, hard, and it comes in numbers.

The first one is **EmbeddingGemma 2** in 8 bits, written in Blood: for text, or built for text and pictures.

## Use

    dist/hagel                 # serves on http://127.0.0.1:8080
    dist/hagel "a text" "more" # prints one line of JSON per text

    curl http://127.0.0.1:8080/v1/embeddings -d '{"input": ["a text", "more"]}'

| Call | |
|---|---|
| `POST /v1/embeddings` | as OpenAI's: `input` (text, texts, token numbers), `dimensions` (768, 512, 256, 128), `encoding_format` (float, base64) |
| `GET /v1/models` | the one model |
| `GET /health`, `GET /metrics` | answer also while the model works |

Audio, video and PDF get status 400, and so do pictures unless hagel is built for them. Another name than `embeddinggemma-2` in `model` gets status 404; no name is fine. There is no login. An input may hold 8,192 tokens and 131,072 bytes.
Token numbers must come from this model's own tokenizer; without its first (2) and last (1) token they get status 400. With LangChain's `OpenAIEmbeddings`, set `check_embedding_ctx_length=False`.
Put the model's own task words first yourself: `task: search result | query: ` for a question, `title: none | text: ` for a document, or its title in place of `none`.
Fields hagel does not know are ignored.

### Pictures

With `dist/hagel-media`, a picture, or words and pictures in any order, give one embedding:

    curl http://127.0.0.1:8080/v1/embeddings -d @- <<END
    {"input": [{"role": "user", "content": [
      {"type": "text", "text": "a red boat"},
      {"type": "image_url", "image_url": {"url": "data:image/png;base64,$(base64 -w0 boat.png)"}}]}]}
    END

- PNG, JPEG, WebP or GIF (its first picture), in the call itself: hagel fetches nothing from the web. A picture is turned upright by its EXIF mark.
- One such message a call, and no other input beside it.
- A call may hold 20,000,000 bytes, and a picture 25,000,000 pixels with no side over 65,535. A picture costs up to 282 of the 8,192 tokens; `usage` counts them.
- hagel adds no task words.

| Setting | Default |
|---|---|
| `HAGEL_LISTEN` | `127.0.0.1` (the container sets `0.0.0.0`) |
| `HAGEL_LISTEN_PORT` | `8080` |
| `BLOOD_THREADS` | the CPUs it may use; a container's CPU limit counts |

## Log

Only lines of JSON, on standard output: `start` (the exact model, its sum and the settings, with what was set and what is the default), one `request` per call, `stop`, and errors.
A request's line holds status, times, and the number of texts, pictures and tokens. It never holds the text, the picture, the embedding, or a path hagel does not know. `/health` and `/metrics` are not logged.

    {"time":"…","level":"info","msg":"request","request_id":3,"method":"POST","path":"/v1/embeddings","status":200,"ms":28.7,"wait_ms":0.9,"texts":2,"tokens":10,"longest":5,"dimensions":256,"encoding":"float"}

`ms` is the whole time in hagel, `wait_ms` the part spent in the queue. `trace_id` is there when the caller sent a `traceparent`.

## Metrics

`GET /metrics` gives Prometheus text: requests by status, tokens, texts, pictures, time per request, time in the queue, and how many requests run and wait.

The queue is there under vLLM's names too (`vllm:num_requests_waiting`, `vllm:num_requests_running`, and `vllm:kv_cache_usage_perc`, always 0), so that the [llm-d router](https://github.com/llm-d/llm-d-router) can choose between hagels, and hold requests back, as it does with vLLM.

## In Kubernetes

| File in `deploy/` | Gives |
|---|---|
| `1-hagel.yaml` | hagel alone: a Deployment, a Service, and a NetworkPolicy that lets nothing out |
| `2-keda.yaml` | as many pods as the queue needs, with KEDA |
| `3-llm-d.yaml` | the llm-d router in front, which reads each pod's queue |
| `nodes-with-avx2.yaml` | a patch for clusters where some CPUs lack AVX2 and nodes are labelled |

Each builds on the first. All pods pass the Pod Security level `restricted`: no root, no rights, nothing to write to. Only the router has a right: to read the pods in its namespace.

## Build

Needs Blood 0.0.26, clang and a folder with musl. The model file (309,855,456 bytes) comes from
[ggml-org/embeddinggemma-2-GGUF](https://huggingface.co/ggml-org/embeddinggemma-2-GGUF) and goes in `models/`; `build.sh` checks its sum. For pictures, put `mmproj-embeddinggemma-2-Q8_0.gguf` (554,821,056 bytes) from the same place there too; `blood test` needs both.

    BLOOD_MUSL_SYSROOT=/path/to/musl ./build.sh            # the program: dist/hagel
    BLOOD_MUSL_SYSROOT=/path/to/musl ./build.sh media      # text and pictures: dist/hagel-media
    BLOOD_MUSL_SYSROOT=/path/to/musl ./image.sh [REGISTRY] # the program and its image, with podman
    blood test --release

The image's name stands in one place: the `image:` line of `deploy/1-hagel.yaml`. `image.sh` puts REGISTRY in front of its last two parts. Commit first; it pushes nothing.

Before you commit: `sh scripts/hooks.sh install LIST`, where LIST is your own file of names that must not get out.

## Measured

2026-12-30, on an Intel Core Ultra 9 285H, a question of 12 tokens, eight requests at a time:

| One container with | requests a second |
|---|---|
| 1 CPU | 19 |
| 2 CPU | 33 |
| 4 CPU | 64 |

It works on as many requests at a time as it has CPUs, so one large container answers about as much as many small ones, and a lone long text gets all the CPUs. Memory: 280 MB for the longest text, 8,192 tokens, and 1,040 MB for four of them at once. That leaves out the model file in the shared file cache, about 210 MB as podman counted it.

## Files

| File | Holds |
|---|---|
| `model.blood` | finding the tensors in the model file (GGUF) |
| `tokens.blood` | text to token numbers |
| `maths.blood` | the sums |
| `gemma.blood` | the model itself, layer by layer |
| `pictures.blood` | a picture in a request: its kind, size and way up |
| `vision.blood` | the model's part that sees: a picture to tokens |
| `serve.blood`, `main.blood` | HTTP, and the start |
| `log.blood` | the lines of JSON |
| `cpu.c` | says so, before all else, when the CPU lacks AVX2 |
| `meters.blood` | the metrics |

## Thanks

The model is Google's, under Apache 2.0. The order of the sums was learnt from
[embeddinggemma.c](https://github.com/QuixiAI/embeddinggemma.c) (MIT); the known answers in `tests/known.json` come from there, made with llama.cpp. Those in `tests/pictures.json` were made with Google's own code in transformers.
