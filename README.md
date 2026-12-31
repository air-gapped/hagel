# hagel

One program, one file, one job. hagel is a set of small programs for Linux x86-64, written in Blood. Each has its model inside, or its models: TinyASR holds many small ones. They need no libraries, plugins, other files or GPU. Only whole films and MP3, M4A, Ogg and WebM sound need more, an [image with FFmpeg](docs/ffmpeg.md). Start as many as you have CPU to spare.

*Hagel* is Swedish for hail. It is small and hard, and it comes in numbers.

hagel is written in Blood, a very young language, mostly by AI agents. It is opinionated: it does what we wanted, the way we wanted it. There are no guarantees of any kind. If you want it different, fork it.

Some things it will never do: need a GPU, fetch a model when it starts, write like a language model, store what it is sent, or have a login of its own.

| Program | What it does |
|---|---|
| [EmbeddingGemma 2](embeddinggemma-2/README.md) | Makes embeddings |
| [Lupe Multilingual Reranker Small](lupe-multilingual-reranker-small/README.md) | Reranks documents for a query |
| [TinyASR](tinyasr/README.md) | Transcribes speech in a named or guessed language |

## Start

You need Linux on x86-64, a CPU with AVX2, FMA, F16C, BMI1, BMI2 and LZCNT (nearly every server since 2015) and Podman or Docker. Nothing else is fetched, and no GPU or account is needed.

Blood's TLS is early and unaudited; hagel uses it only to fetch media over HTTPS, which is off until you [turn it on](docs/media.md).

| Image | Size | Memory to give it |
|---|---:|---:|
| `ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1` | 0.9 GB | 2300 MiB |
| `ghcr.io/air-gapped/hagel/lupe-multilingual-reranker-small:0.1` | 0.2 GB | 1024 MiB |
| `ghcr.io/air-gapped/hagel/tinyasr:0.1` | 1.8 GB | 1024 MiB |

Start one, then ask it from another terminal. It is ready when `curl http://127.0.0.1:8080/health` answers `ok`, after a second or a few.
All the examples use port 8080. To run several at once, change the first `8080` in `-p`, and the port in the calls.

    podman run --rm --read-only --memory 2300m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1
    curl http://127.0.0.1:8080/v1/embeddings -d '{"input": "a red boat"}'

    podman run --rm --read-only --memory 1024m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/lupe-multilingual-reranker-small:0.1
    curl http://127.0.0.1:8080/v1/rerank -d '{"query": "What is the capital of Sweden?", "documents": ["Oslo is the capital of Norway.", "Stockholm is the capital of Sweden."]}'

    podman run --rm --read-only --memory 1024m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/tinyasr:0.1
    curl http://127.0.0.1:8080/v1/audio/transcriptions -F file=@speech.wav

`speech.wav` is a recording of your own, WAV or FLAC. There is no login. Whoever reaches the port can use the model. The commands above let only your own computer in.

The `embeddinggemma-2` image is the media build: it takes text, pictures, sound and frames. The images hold no FFmpeg. What that means:

| Program | Works as it is | Needs [an image you build with FFmpeg](docs/ffmpeg.md) |
|---|---|---|
| EmbeddingGemma 2 | text, pictures, WAV, FLAC, films sent as single frames | whole films, MP3, M4A, Ogg, WebM |
| Lupe | everything (it takes only text) | nothing |
| TinyASR | WAV, FLAC | MP3, M4A, Ogg, WebM and the sound of MP4 films |

Every program also answers these.

| Call | Gives |
|---|---|
| `GET /v1/models` | the one model |
| `GET /health`, `GET /metrics` | an answer even while the model works |

## In Kubernetes

Apply the program's `deploy.yaml`. It makes a Deployment, a Service and a NetworkPolicy, and passes the Pod Security level `restricted`: no root, no extra rights, no place to write. The comments in it say how to choose CPU and memory.

    kubectl create namespace hagel
    kubectl apply -n hagel -f embeddinggemma-2/deploy.yaml
    kubectl port-forward -n hagel deploy/hagel-embeddinggemma-2 8080:8080

Then try the calls above. The Deployments of the others are called `hagel-lupe` and `hagel-tinyasr`.

The NetworkPolicy lets nothing out, but every pod in the cluster in. Narrow `ingress` if that is too open. The tag `0.1` moves with each build, so a restart can bring a newer one. To stay on one build, use its long tag, `0.1.` and a date and time.

These are written for EmbeddingGemma 2.

| File | What it does |
|---|---|
| [deploy/keda.yaml](deploy/keda.yaml) | Scales the number of pods to suit the queue, with KEDA |
| [deploy/llm-d.yaml](deploy/llm-d.yaml) | Puts the [llm-d router](https://github.com/llm-d/llm-d-router) in front. It reads each pod's queue and may read the pods in its namespace. Release 1.1.0 lets only text through, no pictures, sound or video |
| [deploy/nodes-with-avx2.yaml](deploy/nodes-with-avx2.yaml) | Keeps hagel on nodes with AVX2, where some lack it |

## Settings

Give them as environment variables, for example `podman run -e BLOOD_THREADS=2 …`. These are for every program. Each program's page names its own.

| Setting | Default |
|---|---|
| `HAGEL_LISTEN`, one IPv4 address | `127.0.0.1` (the container sets `0.0.0.0`) |
| `HAGEL_LISTEN_PORT` | `8080` |
| `BLOOD_THREADS` | the CPUs it may use, including a container's CPU limit |

## Limits

Each program's page has its numbers. This is the same for all.

| When a limit is reached | What the caller gets |
|---|---|
| The body is too big | 413, at once if the call gives its length |
| There is no room for more calls, bodies or answers | 503 with `Retry-After`, before any work |
| A call waits too long in the queue | 503 with `Retry-After` and the time waited |
| A call takes too long to come in | 408 |
| The caller takes too long to read the answer | the connection closes |

Short calls have extra room and places of their own. With two CPUs or more, long calls also leave a worker free for them, so give hagel at least two when long and short calls mix.

A few connections are kept free. Above that, one that is open gives way for each new one: first one without a call or an answer, last one with a call still coming in, never one whose call waits or is worked on.

Callers who send large calls slowly hold room while they send, and a handful of them can make others get 503. If you do not know your callers, put a proxy in front that limits each one.

## Log and metrics

The log is JSON lines on standard output. It leaves out texts, pictures, sound and answers. It can hold the names of up to three fields hagel does not know, and the host and path of a media address that failed.

- `start` gives the exact model and its checksum, the limits, and which settings are defaults. `calls_at_once` and `long_calls_at_once` say how many calls it works on together. `memory_limit` is the container's, if there is one.
- `request` comes once per call, but not for `/health` and `/metrics`. `ms` runs from the end of the upload to the answer, and `wait_ms` is the part spent in the queue. `trace_id` is there when the caller sent a `traceparent`.

`GET /metrics` gives Prometheus text: requests by status, their time, the time in the queue, and how many run and wait. The queue also stands under vLLM's names, so that the llm-d router can choose between pods as it does with vLLM.

## Build

On Ubuntu 24.04 or newer, with git, curl, make, gcc, clang, lld and Podman, this makes a program's images from nothing and runs its tests. The [workflow](.github/workflows/images.yml) runs the same, and on a tag that begins with `v` it also pushes.

    scripts/ci.sh PROGRAM

PROGRAM is the name of the program's folder. Step by step it is this:

    eval "$(scripts/tools.sh)"            # Blood 0.0.28 and musl, in dist/tools
    scripts/awslc.sh                      # once, for EmbeddingGemma 2: AWS-LC, with Podman
    scripts/models.sh PROGRAM             # the model files, by checksum, converted where needed
    ./build.sh PROGRAM [media]            # the program, in dist/
    ./image.sh PROGRAM [media] [REGISTRY] # its image, from a clean commit
    scripts/try-image.sh PROGRAM [media] IMAGE # start it and ask it something

Only EmbeddingGemma 2 has two builds: with `media`, and without for text alone. The image without it gets `-text` at the end of its name. REGISTRY goes in front of the last two parts of the name. Nothing is pushed.

To use Blood and musl of your own, set `BLOOD_MUSL_SYSROOT` to the folder with musl's `include/`, `lib/` and `COPYRIGHT`.

Start a program you have built from `dist/`: `HAGEL_LISTEN_PORT=18080 dist/embeddinggemma-2-media`.

Every image holds the licence texts of all that is in it under `/licenses`. The image build stops if one is missing.

## Work on it

    blood check && blood lint --dead
    BLOOD_JOBS=3 blood test --release

Run them from the root, with the models of all programs in `models/`. `scripts/ffmpeg.sh` and `scripts/films.sh make dist/films` make the FFmpeg and the films they read, with Podman and with an FFmpeg of your own. A test without its file fails and says which. With more than three test jobs, the tests of slow readers can run out of time.
Before committing, run `sh scripts/hooks.sh install LIST`. LIST is your own file of names that must not get out. The hooks need gitleaks. They look for those names and for secrets, build every program and run the quick tests. `main` moves only to a commit that has passed. After a rebase, run `sh scripts/hooks.sh check` first.

See [how to add a program](docs/many-models.md).

## Licence

Our own code and the pictures, sounds and films we made for the tests are under [MIT](LICENSE). The rest is not ours:

- The models. `MODEL` and `LICENSE` in each program's folder say which.
- The parts of TinyASR adapted from blood-stt and TinyASR, under Apache 2.0. The first lines of each such file say so, and [THIRD-PARTY.md](tinyasr/THIRD-PARTY.md) lists what we changed and names the numbers that come from Arm.
- The [six speech clips](tinyasr/speech/ORIGIN), under CC BY 4.0.
- The [answers](embeddinggemma-2/tests/ORIGIN) the tests compare with, which other programs and the models gave. Ten are from embeddinggemma.c, under its maker's MIT licence.
