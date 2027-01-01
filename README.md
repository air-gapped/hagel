![Hailstones fall and build the word hagel](docs/hail/hagel.gif)

# hagel

Small AI models that run on the CPU you have to spare. Each program is one file with its model inside.

| | What it does | API |
|---|---|---|
| [**EmbeddingGemma 2**](embeddinggemma-2/README.md) | Turns text, pictures, sound and video into embeddings | OpenAI |
| [**Lupe**](lupe-multilingual-reranker-small/README.md) | Puts documents in order for a query | Cohere, Jina |
| [**TinyASR**](tinyasr/README.md) | Turns speech into text, from files or [while somebody speaks](tinyasr/README.md#write-while-somebody-speaks), in 75 languages, all inside | OpenAI, also Realtime |

No GPU, and nothing to install beside it. Everything is inside, so it also starts on a closed network. *Hagel* is Swedish for hail: small, hard, and it comes in numbers.

hagel is written in Blood, a very young language, mostly by AI agents. It is opinionated: it does what we wanted, the way we wanted it. There are no guarantees of any kind. If you want it different, fork it.

## Try it

You need Podman or Docker on Linux, and an x86-64 processor with AVX2. There is no build for ARM. Start a program, give it a few seconds, and ask it from another terminal.

### Embeddings

```sh
podman run --rm -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1
```

```sh
curl http://127.0.0.1:8080/v1/embeddings \
  -d '{"input": "a red boat"}'
```

### Reranking

```sh
podman run --rm -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/lupe-multilingual-reranker-small:0.1
```

```sh
curl http://127.0.0.1:8080/v1/rerank \
  -d '{"query": "What is the capital of Sweden?",
       "documents": ["Oslo is the capital of Norway.",
                     "Stockholm is the capital of Sweden."]}'
```

### Speech to text

`speech.wav` is a recording of your own, in WAV or FLAC. MP3 and M4A need [an image with FFmpeg](docs/ffmpeg.md).

```sh
podman run --rm -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/tinyasr:0.1
```

```sh
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@speech.wav
```

There is no login: whoever reaches the port can use the model. The commands above let in only your own computer.

## Read more

- [Run it for real](docs/run.md): Kubernetes, memory, settings, limits, log and metrics
- [Whole films, MP3 and other formats](docs/ffmpeg.md): build an image with FFmpeg
- [Let it fetch media by address](docs/media.md): HTTPS, S3 and folders
- [Check where an image or a program came from](docs/check-origin.md)
- [Build and change it](docs/build.md): from source, tests, and how to add a program

## What it will never do

Need a GPU, fetch a model when it starts, write like a language model, store what it is sent, or have a login of its own.

## Licence

Our own code is under [MIT](LICENSE). The models and some parts of TinyASR have [licences of their own](docs/licences.md).
