# hagel

One model, one file, one job. A hagel is a small program for Linux x86-64, written in Blood. The model is inside the program. It needs no libraries, plugins, other files or GPU. Start as many as you have CPU to spare.

*Hagel* is Swedish for hail. It is small and hard, and it comes in numbers.

| Program | What it does |
|---|---|
| [EmbeddingGemma 2](embeddinggemma-2/README.md) | Makes embeddings |
| [Lupe Multilingual Reranker Small](lupe-multilingual-reranker-small/README.md) | Reranks passages for a question |
| [TinyASR](tinyasr/README.md) | Transcribes speech in a named or detected language |

## Start

You need Linux on x86-64, a CPU with AVX2 (nearly every server since 2015) and Podman or Docker. Nothing else is fetched, and no GPU or account is needed.

| Image | Size | Memory to give it |
|---|---:|---:|
| `ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1` | 0.9 GB | 2300 MiB |
| `ghcr.io/air-gapped/hagel/lupe-multilingual-reranker-small:0.1` | 0.2 GB | 1024 MiB |
| `ghcr.io/air-gapped/hagel/tinyasr:0.1` | 1.9 GB | 1024 MiB |

Start one, then ask it from another terminal. It is ready when `curl http://127.0.0.1:8080/health` answers `ok`, after a second or a few.
All the examples use port 8080. To run several at once, change the first `8080` in `-p`, and the port in the calls.

    podman run --rm --read-only --memory 2300m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1
    curl http://127.0.0.1:8080/v1/embeddings -d '{"input": "a red boat"}'

    podman run --rm --read-only --memory 1024m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/lupe-multilingual-reranker-small:0.1
    curl http://127.0.0.1:8080/v1/rerank -d '{"query": "What is the capital of Sweden?", "documents": ["Oslo is the capital of Norway.", "Stockholm is the capital of Sweden."]}'

    podman run --rm --read-only --memory 1024m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/tinyasr:0.1
    curl http://127.0.0.1:8080/v1/audio/transcriptions -F file=@speech.wav

`speech.wav` is a recording of your own, WAV or FLAC. There is no login: whoever reaches the port can use the model. The commands above let only your own computer in.

The `embeddinggemma-2` image is the media build: it takes text, pictures, sound and frames. The images hold no FFmpeg. What that means:

| Program | Works as it is | Needs [an image you build with FFmpeg](docs/ffmpeg.md) |
|---|---|---|
| EmbeddingGemma 2 | text, pictures, WAV, FLAC, films sent as single frames | whole films, MP3, M4A, Ogg, WebM |
| Lupe | everything (it takes only text) | nothing |
| TinyASR | WAV, FLAC | MP3, M4A, Ogg, WebM and the sound of MP4 films |

In Kubernetes, apply the program's `deploy.yaml`. It needs no special rights. It asks for one CPU in `requests` and may use four, its `limits`. The limit decides how many threads it starts; the request is what the node keeps free for it, also when it rests. On a node that is always busy, raise the request to the limit, or calls get slower. A limit of one CPU works too, but slower. Then try it with `kubectl port-forward deploy/hagel 8080:8080` and the calls above (`hagel-lupe` and `hagel-tinyasr` for the others).

Its NetworkPolicy lets nothing out, but every pod in the cluster in, and there is no login. Narrow `ingress` if that is too open. The tag `0.1` moves with each build, so a restart can bring a newer one. To stay on one, use its long tag, `0.1.` and a date and time, listed with the image on GitHub.

To use a program you have built yourself, start it from `dist/`: `HAGEL_LISTEN_PORT=18080 dist/hagel`. Without the setting it listens on port 8080.

Each program's page has its calls. Every program also answers these.

| Call | Gives |
|---|---|
| `GET /v1/models` | the one model |
| `GET /health`, `GET /metrics` | an answer even while the model works |

## Limits

Each program sets its limits. See its page for the numbers. Hagel limits the bytes held by calls and answers, and how many calls and connections it keeps. Short calls get extra room and queue places. Give hagel at least two CPUs when long and short calls mix. Long calls leave a worker free when there is more than one CPU.

| When a limit is reached | What the caller gets |
|---|---|
| The body is too big | 413 at the headers if the length is known, otherwise before the call joins the queue |
| Room for bodies, answers or calls runs out | 503 with `Retry-After`. No work starts if the answer will not fit |
| A call waits too long | 503 with the time waited and `Retry-After` |
| A call takes too long to come in | 408 |
| The caller takes too long to read the answer | the connection closes |

When connections are full, one gives way for each new one. First to go is one with no call or answer, then one with an answer, and last one with a call still coming in or just received. Within each group, the one that has been still the longest goes first. When closing idle connections, hagel leaves calls that are waiting or being worked on alone.
`/health` and `/metrics` are never refused for memory.

Callers who send large calls slowly hold that room while they send. A handful of them can make others with large calls get 503. If you do not know your callers, put a proxy in front that limits each one.

## Settings

Give them as environment variables, for example `podman run -e HAGEL_LANGUAGES=sv,en …`. These are for every program. Each program's page names its own.

| Setting | Default |
|---|---|
| `HAGEL_LISTEN` | `127.0.0.1` (the container sets `0.0.0.0`) |
| `HAGEL_LISTEN_PORT` | `8080` |
| `BLOOD_THREADS` | the CPUs it may use, including a container's CPU limit |

## Log

The program writes JSON lines to standard output. The `start` line gives the exact model, its sum, the limits and which settings have their default values. `calls_at_once` and `long_calls_at_once` say how many calls it works on together, and `memory_limit` gives the container's limit if there is one. There is one `request` line per call, except for `/health` and `/metrics`. There are also `stop` and error lines.

A request line gives the status, times and counts for the program. It leaves out paths hagel does not know. `ms` is the time from the end of the call's upload until its answer. `wait_ms` is the part spent in the queue. `trace_id` is there when the caller sent a `traceparent`.

## Metrics

`GET /metrics` gives Prometheus text. It counts requests by status, time per request, time in the queue, and how many requests run and wait.

The queue uses vLLM's names too (`vllm:num_requests_waiting`, `vllm:num_requests_running`, and `vllm:kv_cache_usage_perc`, always 0). The [llm-d router](https://github.com/llm-d/llm-d-router) can choose between hagels and hold requests back as it does with vLLM.

## In Kubernetes

Apply the program’s `deploy.yaml` first. The examples below use EmbeddingGemma 2’s `hagel` Deployment name.

| File | What it does |
|---|---|
| [deploy/2-keda.yaml](deploy/2-keda.yaml) | Scales the number of pods to suit the queue, with KEDA |
| [deploy/3-llm-d.yaml](deploy/3-llm-d.yaml) | Puts the llm-d router in front to read each pod's queue |
| [deploy/nodes-with-avx2.yaml](deploy/nodes-with-avx2.yaml) | Patches the Deployment when some CPUs lack AVX2 and nodes are labelled |

All pods pass the Pod Security level `restricted`. They run without root, extra rights or a place to write. The router can read pods in its namespace.

## Build

Use Blood 0.0.28, clang and a folder with musl's headers and libraries. To make that folder on Linux x86-64, unpack [musl](https://musl.libc.org/) and run `./configure --prefix=/path/to/musl --disable-shared && make && make install` in its source tree. Copy its `COPYRIGHT` to the same prefix. Set `BLOOD_MUSL_SYSROOT` to that prefix, which now holds `include/` and `lib/`.

For EmbeddingGemma 2, run `scripts/awslc.sh` once. It needs Podman and the internet, and makes the [AWS-LC](https://github.com/aws/aws-lc) library in `dist/awslc-musl`. The other programs do without it.

`scripts/tools.sh` can fetch the pinned Blood and make musl for you, in `dist/tools`. It prints the two lines that set them up.

Run from the workspace root and use the program's folder name as PROGRAM. `scripts/models.sh` fetches the model files at pinned revisions, checks their sums and converts them where that is needed.

    scripts/models.sh PROGRAM
    BLOOD_MUSL_SYSROOT=/path/to/musl ./build.sh PROGRAM [media]
    BLOOD_MUSL_SYSROOT=/path/to/musl ./image.sh PROGRAM [media] [REGISTRY]
    BLOOD_JOBS=3 blood test --release

The build checks the model files' sums. The image build needs Podman and a clean commit. It pushes nothing.
Every image holds the licence texts of all that is in it under `/licenses`: the program and its model, Blood, musl, and AWS-LC or FFmpeg where they are used.
The build takes them from the versions it links in, and stops if one is missing.
The name on the `image:` line of the program's `deploy.yaml` goes with the media image or the only image.
For a program with both builds, omit `media` to build the text image with `-text` at the end of its name.
REGISTRY goes in front of the last two parts of the name. Use `localhost` or a name with a dot, colon or slash.

`scripts/ci.sh PROGRAM` does all of this from nothing on Ubuntu 24.04. The [workflow](.github/workflows/images.yml) runs it, and on a tag that begins with `v` also `scripts/push.sh`.

Three test jobs leave the slow-reader tests enough processor time to finish within 30 seconds while sound and video tests run.
Before committing, run `sh scripts/hooks.sh install LIST`. LIST is your own file of names that must not get out.

## Files

| File | Holds |
|---|---|
| `workspace.blood` | workspace members, Blood version and grants |
| `shared/gguf.blood` | finding the tensors in a GGUF file |
| `shared/maths.blood` | the sums |
| `shared/sound.blood` | reading WAV, FLAC and [optional FFmpeg sound](docs/ffmpeg.md) into mono samples at 16 kHz |
| `shared/fetch.blood` | fetching [media by address](docs/media.md) |
| `shared/form.blood` | reading multipart fields and locating the file in the request |
| `shared/log.blood` | JSON log lines |
| `shared/program.blood`, `shared/server.blood` | model mappings, HTTP and the JSON form of refusals |
| `shared/resample.blood` | turning other sample rates into 16 kHz |
| `shared/cpu.c` | stops the program at start, with one line in the log, if the CPU lacks AVX2 |
| `shared/limits.blood` | how much comes in at a time, and the queue |
| `shared/meters.blood` | the metrics |
| `scripts/awslc.sh` | makes AWS-LC for musl by its packagers' own recipe |
| `scripts/tools.sh`, `scripts/models.sh` | fetch Blood, musl and the model files by sum |
| `scripts/ci.sh`, `scripts/push.sh` | make a program's images from nothing, and push them |

See [how to add a program](docs/many-models.md).
