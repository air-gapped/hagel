# EmbeddingGemma 2

An 8-bit model that makes embeddings of text, pictures, sound and video.

## Use

This image takes all the calls below but those marked FFmpeg. [The front page](../README.md#start) has more on starting.

    podman run --rm --read-only --memory 2300m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1

    curl http://127.0.0.1:8080/v1/embeddings -d '{"input": ["a text", "more"]}'

`POST /v1/embeddings` takes OpenAI's fields and answers in OpenAI's form.

| Field | Values |
|---|---|
| `input` | a text, a list of up to 2,048 texts, token numbers, or [one message with media](#pictures-sound-and-video) |
| `dimensions` | 768 (default), 512, 256, 128. Keep 768 for pictures and film: at 128 the maker's score for them falls from 59.0 to 45.7, for text from 61.4 to 57.9 ([card](https://huggingface.co/google/embeddinggemma-2)) |
| `encoding_format` | `float` (default), `base64` |
| `model` | `embeddinggemma-2`, or left out. Another name gets status 404 |

Put the model's task words first, for it adds none itself: `task: search result | query: ` for a question and `title: none | text: ` for a document. Replace `none` with its title if it has one.

    curl http://127.0.0.1:8080/v1/embeddings -d '{"input": ["task: search result | query: When does the library open?", "title: none | text: The library opens at nine.", "title: none | text: The boat is red."]}'

Every embedding has length one, so the dot product of two says how near they are. Here the question and the right text give 0.91, the question and the other text 0.61.

Token numbers must come from this model's own tokenizer, with its first (2) and last (1) token. Without them they get status 400.

| Client | What it needs |
|---|---|
| OpenAI's Python client | nothing more, also for pictures |
| LangChain's `OpenAIEmbeddings` | `check_embedding_ctx_length=False`. Without it LangChain sends OpenAI's token numbers |
| LiteLLM | `dimensions` inside `extra_body`: `extra_body={"dimensions": 128}` |

`<eos>` and the like, written in a text, are read as letters, not as the model's own marks.

The clients were tried on 2026-12-30: openai 3.76.1, langchain-openai 1.8.11 and LiteLLM 1.116.0.

## Pictures, sound and video

Send one message. Its parts can be of several kinds, and their order counts. It gives one embedding and must be the only input in its call. This one runs from the checkout and needs curl 7.82 or newer.

    curl http://127.0.0.1:8080/v1/embeddings --json @- <<END
    {"input": [{"role": "user", "content": [
      {"type": "text", "text": "a red house"},
      {"type": "image_url", "image_url": {"url": "data:image/png;base64,$(base64 -w0 embeddinggemma-2/tests/pictures/exact.png)"}}]}]}
    END

| Part | Takes | Tokens |
|---|---|---:|
| `{"type": "text", "text": "…"}` | words | |
| `{"type": "image_url", "image_url": {"url": "data:image/png;base64,…"}}` | PNG, JPEG, WebP, GIF (its first picture). Up to 8 in a call | up to 282 each |
| `{"type": "input_audio", "input_audio": {"data": "…", "format": "wav"}}` | WAV or FLAC, with `format` `wav` or `flac`. One in a call, up to 30 seconds, 8 to 192 kHz | 25 a second, and 2 |
| `{"type": "video_url", "video_url": {"url": "data:video/jpeg;base64,FRAME1,FRAME2"}}` | JPEG frames in the order they play, all of one size once turned upright | up to 142 a frame |
| `{"type": "video_url", "video_url": {"url": "data:video/mp4;base64,…"}}` | FFmpeg: a whole film. The bytes decide the kind, but the type must not be `jpeg` | up to 142 a frame |
| `input_audio` as above | FFmpeg: also MP3, M4A, Ogg and WebM. The bytes decide the kind, and `format` is ignored | as above |

- **FFmpeg** marks what needs [an image you build](../docs/ffmpeg.md).
- Of a video hagel keeps up to 32 frames. A longer list is thinned out evenly and keeps both ends. Of a film it takes one frame a second, and spreads the 32 evenly when the film is longer. See [films](../docs/media.md#films).
- A picture may hold 25,000,000 pixels, or 12,500,000 with 16 bits a colour. Pictures are turned upright by their EXIF mark.
- Send PDF pages as PNG or JPEG.
- In place of `data:…` you can send a web address or a `file://` one, once the owner has [allowed it](../docs/media.md). Sound then goes in `{"type": "audio_url", "audio_url": {"url": "…"}}`.
- Base64 makes a file a third larger, so a call of 20 MB holds just under 15 MB of files.
- A part that is wrong gets status 400. The message says what to send, and `error.param` says where, such as `input[0].content[1].input_audio.format`.

## Limits

[The front page](../README.md#limits) says what a caller gets when a limit is reached.

| What | Limit |
|---|---|
| One input | 8,192 tokens, all its parts together, and 131,072 bytes of text |
| One call | 300,000 tokens, and 20 MB (8 MB in the text build) |
| Bodies coming in, waiting and being worked on | 80 MB, with 16 MB more for calls under 64 KB |
| Answers from before work begins until the last byte is read | 84 MB, with 16 MB more for answers under 64 KB |
| Calls waiting or being worked on | 64, with 16 more for short ones |
| Time in the queue | 30 seconds, 120 for long texts, 300 for pictures, sound and video |
| Time to send a call | 30 seconds, and 5 without a byte |
| Time to read an answer | 60 seconds, and 10 without reading any of it |
| Open connections | 256, of which 32 are kept free |

A call is long if its body is over 1 KB or if it has media. On one CPU, long calls can be refused while many short ones come.
With more CPUs hagel works on more calls at once, but on no more long ones than the memory limit has room for. At 2300 MiB that is three.
When the caller hangs up, the work stops. When hagel is told to stop, it gives the calls it has 20 seconds.
Hagel closes a connection that has been idle for 30 seconds. Let a proxy in front close its own before that.

## Settings

These are for the media build, beside [those of every program](../README.md#settings).

| Setting | What it does |
|---|---|
| `HAGEL_FFMPEG` | the full path of [the FFmpeg](../docs/ffmpeg.md) that reads films and more kinds of sound |
| `HAGEL_MEDIA_HOSTS`, `HAGEL_MEDIA_PATH` | the hosts and the folder that [media may be fetched from](../docs/media.md) |
| `HAGEL_MEDIA_CA`, `SSL_CERT_FILE` | the certificate authorities to trust there |

## Speed

Measured 2026-12-31 on performance cores of an Intel Core Ultra 9 285H. Each row is the middle of three tries.

| | 1 core | 2 cores | 4 cores |
|---|---:|---:|---:|
| Questions of 14 tokens, eight at a time | 22 a second | 41 a second | 78 a second |
| Ten seconds of sound | 2.5 s | | 0.9 s |
| One picture | | | 4 s |
| A text of 8,000 tokens | | | 20 s |

Twelve pictures sent at once took 48 seconds on four cores, 15 a minute. Small and large pictures take about as long.
One large container answers about as many short calls as several small ones with as many cores together.

## Build

[The front page](../README.md#build) has the steps. The text build is `dist/embeddinggemma-2`, the media build `dist/embeddinggemma-2-media`. With arguments they print one line of JSON per text: `dist/embeddinggemma-2 "a text" "more"`.

## Thanks

The model is Google's, under [Apache 2.0](LICENSE). See the [model note](MODEL). The order of the sums was learnt from [embeddinggemma.c](https://github.com/QuixiAI/embeddinggemma.c) (MIT). The known answers in `tests/known.json` come from there and were made with llama.cpp. Those for pictures, sound and video were made with Google's own code in transformers.
