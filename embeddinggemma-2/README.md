# EmbeddingGemma 2

Turns text, pictures, sound and video into embeddings: lists of numbers that lie close together when the contents are alike. The API is OpenAI's.

## Start it

```sh
podman run --rm -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1
```

For Kubernetes, memory and settings, see [Run it for real](../docs/run.md).

## Embed text

Send one text, or a list of them. You get one embedding for each. If your client sends the name of a model, it must be `embeddinggemma-2`.

```sh
curl http://127.0.0.1:8080/v1/embeddings \
  -d '{"input": ["a red boat", "a blue car"]}'
```

## Search

The model does better when each text says what it is for. Write `task: search result | query: ` before a query, and `title: none | text: ` before a document. If the document has a title, put it in place of `none`.

```sh
curl http://127.0.0.1:8080/v1/embeddings \
  -d '{"input": [
        "task: search result | query: When does the library open?",
        "title: none | text: The library opens at nine.",
        "title: none | text: The boat is red."]}'
```

Then take the dot product of the query and each document. The highest is the best match: here 0.91 for the library and 0.61 for the boat.

## Embed a picture

Send one message with a list of parts. Together they give one embedding, so a picture can have words beside it. `house.png` is a picture of your own.

```sh
curl http://127.0.0.1:8080/v1/embeddings -d @- <<END
{"input": [{"role": "user", "content": [
  {"type": "text", "text": "a red house"},
  {"type": "image_url", "image_url": {
    "url": "data:image/png;base64,$(base64 -w0 house.png)"}}
]}]}
END
```

It can be PNG, JPEG, WebP or GIF. Send PDF pages as PNG or JPEG.

## Embed sound

The call is the same, with this part in place of the picture. It takes WAV and FLAC.

```json
{"type": "input_audio", "input_audio": {"data": "BASE64", "format": "wav"}}
```

For MP3, M4A, Ogg and WebM, [add FFmpeg](../docs/ffmpeg.md).

## Embed video

Send the frames as JPEG, in order and all of one size, with a comma between them.

```json
{"type": "video_url", "video_url": {"url": "data:video/jpeg;base64,FRAME1,FRAME2"}}
```

To send a whole film instead, [add FFmpeg](../docs/ffmpeg.md). To send an address instead of the file, [allow it first](../docs/media.md).

## Make the embeddings smaller

An embedding has 768 numbers. Add `"dimensions": 256` to the call for fewer: 512, 256 or 128. Text stands it well, pictures and film do not. At 128 the [maker's score](https://huggingface.co/google/embeddinggemma-2) for text falls from 61.4 to 57.9, and for pictures and film from 59.0 to 45.7.

## Call it from Python

- **OpenAI's client** works as it is.
- **LangChain's `OpenAIEmbeddings`** needs `check_embedding_ctx_length=False`.
- **LiteLLM** needs `dimensions` inside `extra_body`.

## What fits in a call

A call can hold many texts, and each gets its own embedding. A text that is too long is refused, not cut, so split it first.

| | At most |
|---|---|
| One text | 8,192 tokens, about 6,000 words of English |
| One call | 2,048 texts, together 300,000 tokens and 20 MB (8 MB in the text build) |

A message with pictures, sound or video must be alone in its call.

| | At most |
|---|---|
| Pictures | 8, of 25 million pixels each, or 12.5 million with 16 bits per colour |
| Sound | one, of 30 seconds |
| Video | 32 frames each; a longer list is thinned out evenly |

Its parts share 8,192 tokens: a picture takes up to 282, a frame up to 142, and a second of sound 25. Base64 makes files a third larger, so 20 MB holds just under 15 MB of them.

A call that asks for too much gets status 400 or 413, and the message says what to change.

## How fast it is

Measured on 2026-12-31, on four performance cores of an Intel Core Ultra 9 285H.

| | Time |
|---|---:|
| A text of 8,000 tokens | 20 s |
| One picture | 4 s |
| Ten seconds of sound | 0.9 s |

With queries of 14 tokens, sent eight at a time, it answers 78 a second. One core alone answers 22 a second, and takes 2.5 seconds for the sound.

## Where it comes from

The model is Google's, under [Apache 2.0](LICENSE), with its numbers rounded to eight bits. Google asks everybody who runs it to follow the [Gemma Prohibited Use Policy](https://ai.google.dev/gemma/prohibited_use_policy). [MODEL](MODEL) names the exact files. How to calculate it was learnt from [embeddinggemma.c](https://github.com/QuixiAI/embeddinggemma.c).

To build the program yourself, see [Build and change it](../docs/build.md).
