# Pictures, sound and video over HTTP

The media build embeds text, pictures, sound and video frames. Compatibility was checked against published types and examples on 2026-12-30.

## The form

    POST /v1/embeddings
    {"model": "embeddinggemma-2",
     "input": [{"role": "user", "content": [
       {"type": "text", "text": "a red boat"},
       {"type": "image_url", "image_url": {"url": "data:image/png;base64,iVBO…"}}]}]}

One input gives one vector. The message's `content` is a nonempty list of parts. It may mix kinds, and their order counts. The answer uses OpenAI's embeddings format.

- **Why this one:** by their code, both OpenAI clients, LiteLLM, vLLM and llama.cpp let it through unchanged. No other form does.
  vLLM needs `role`; LiteLLM refuses a call without `input`.
- For sound, use `input_audio` with `format` set to `wav` or `flac`. Put the file's base64 directly in `data`. With [FFmpeg sound](../docs/ffmpeg.md) enabled, the server ignores `format` and also accepts MP3, M4A, Ogg and WebM.
- A video uses JPEG frames in playback order, with each frame independently base64-encoded and joined with commas after `data:video/jpeg;base64,`. Extract frames at the desired rate before sending. Hagel keeps up to 32 per video and samples longer lists uniformly.

Send a local WAV file with curl.

    curl http://127.0.0.1:8080/v1/embeddings -H 'Content-Type: application/json' --data-binary @- <<END
    {"input":[{"role":"user","content":[
      {"type":"input_audio","input_audio":{"data":"$(base64 -w0 clip.wav)","format":"wav"}}
    ]}]}
    END

Send two local JPEG frames in one video part.

    curl http://127.0.0.1:8080/v1/embeddings -H 'Content-Type: application/json' --data-binary @- <<END
    {"input":[{"role":"user","content":[
      {"type":"video_url","video_url":{"url":"data:video/jpeg;base64,$(base64 -w0 frame-0.jpg),$(base64 -w0 frame-1.jpg)"}}
    ]}]}
    END

Wrong parts get status 400 with `error.type` set to `invalid_request_error`. The message tells the caller what to send, and `error.param` gives the zero-based path, such as `input[0].content[1].input_audio.format`.

## Left out, and said so with status 400

| | Why |
|---|---|
| More than one input with media in a call | vLLM makes one vector of two, llama.cpp makes two |
| Web addresses for media, by default | hagel calls out only to hosts its owner has named; see [media by address](../docs/media.md) |
| vLLM's `messages` without `input` | LiteLLM stops it on the way |
| Bare `{"text", "image"}` as SGLang and Ollama take it | those two do not agree with each other either |
| Sound over 30 seconds | Shorten the sound |
| Full video files, without `HAGEL_FFMPEG` | Send JPEG frames, or see [video](video.md) |
| JPEG frames of different sizes in one video part | Send frames of one size after EXIF orientation |

## The standard

OpenAI's [/v1/embeddings](https://developers.openai.com/api/reference/resources/embeddings/methods/create) has five fields:
`input`, `model`, `dimensions`, `encoding_format`, `user`. `input` is text or token numbers. There is no place for media.
The [OpenAI Chat Completions types](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create) have the same text and image forms and the same `input_audio` object for WAV. OpenAI lists WAV and MP3. hagel accepts WAV and FLAC by default. The published OpenAI chat types have no `video_url` part.

vLLM publishes an embeddings request type with chat messages in `input`. Its multimodal examples show both WAV in `input_audio` and comma-separated base64 JPEG frames in `video_url`. [vLLM embeddings protocol](https://docs.vllm.ai/en/latest/api/vllm/entrypoints/pooling/embed/protocol/#vllm.entrypoints.pooling.embed.protocol.EmbeddingChatInputRequest), [vLLM multimodal inputs](https://docs.vllm.ai/en/latest/features/multimodal_inputs/).

## Who takes what

| Program or service | Pictures | Sound | Video | Form | Read in |
|---|---|---|---|---|---|
| vLLM 0.36.0 | yes | yes | yes | `messages`, or `input: [{role, content}]` | vllm/entrypoints/pooling/embed/protocol.py:78 |
| llama.cpp b13810 | yes | yes | in part | `input: [{content}]` | tools/server/server-context.cpp:7288 |
| SGLang 1.0.1 | yes | no | yes | `input: [{text, image, video}]`; drops other fields **without an error** | srt/entrypoints/openai/protocol.py:1607 |
| Ollama 0.40.26 | yes | yes | no | `input: [{text, image, audio}]`, bare base64 | server/routes.go:1156 |
| text-embeddings-inference 1.10.1 | no | no | no | text; does not know this model | router/src/http/types.rs:282 |
| LiteLLM 1.116.0 | passes | passes | passes | any `input` | proxy/route_llm_request.py:308 |
| llm-d router 1.1.0 | **400** | **400** | **400** | text; its main branch lets this form through since 2026-12-17 | request/types.go:311 |
| Gemini | yes | yes | yes | `content.parts[].inline_data` | [guide](https://ai.google.dev/gemini-api/docs/embeddings) |
| Cohere embed v5 | yes | no | no | `inputs: [{content}]`, own path | [reference](https://docs.cohere.com/reference/embed) |
| Jina v5.1 omni | yes | yes | yes | `input: [{image}]`, or `{content: [{audio}]}` | [openapi](https://api.jina.ai/openapi.json) |
| Voyage 3.5 | yes | no | yes | `inputs: [{content}]`, own path | [reference](https://docs.voyageai.com/reference/multimodal-embeddings-api) |

So pictures cannot go through `deploy/3-llm-d.yaml` yet. That waits for the llm-d router's next release.

## What the model wants

From its [card and files](https://huggingface.co/google/embeddinggemma-2/tree/f9972ac22e696a105c482202646979e33e4b5a1e):

- 8,192 tokens for one input, all kinds together. A picture costs up to 280, a second of sound 25, a picture from a video 140.
- The caller writes the task words. For a question: `task: search result | query: `. For a document: `title: none | text: `.
  The card says none beside media; the transformers page uses the document words there and advises trying both.
- Vectors of 128 numbers are meant for text; for pictures the card's score falls from 59.0 (768 numbers) to 45.7.

hagel's text was held against the same files: tokens, window, mean, scaling, sizes and longest input agree. One difference is meant:
`<eos>` and the like, written in a text, are read as letters, not as the model's own marks.

## What fits in one call

The body cap is 20,000,000 bytes. A file of `n` bytes contributes `4 × ceil(n / 3)` base64 bytes. JSON, URL prefixes, commas and text use the rest. The shared body cap leaves less than 15,000,000 file bytes in total, so a single large file can use almost the whole body. Measure the JSON body to know the exact byte count.

| Kind | Limit | Example file bytes → base64 bytes | Media tokens at the limit |
|---|---|---|---:|
| Picture | 8 per call | 200,000 → 266,668 each | 2,240 |
| Video | Up to 32 retained JPEG frames per video | 250,000 → 333,336 each | 4,480 per video |
| Sound | One sound, up to 30 seconds | 960,044 → 1,280,060 for 30 s of 16 kHz mono 16-bit PCM WAV with a 44-byte header | 750 |

Two videos of 32 frames each can share a call within the body and token limits.

File sizes vary with encoding, source sample rate and channels. Thirty seconds decoded to mono at 16 kHz is at most 480,000 samples or 1,920,000 bytes of float32 samples. The sound reader checks duration when it reads the file. The parts reader checks counts and base64.

| Example call | Base64 bytes before JSON | Media tokens before text and marks | Limit reached first |
|---|---:|---:|---|
| 8 pictures and 32 frames at 200,000 file bytes each, plus the WAV above | 11,946,780 | 7,470 | Media counts and duration. Up to 722 tokens remain for text and marks. |
| 32 frames at 500,000 file bytes each | 21,333,376 | 4,480 | Body. Use smaller JPEGs or fewer frames. |
| Two 32-frame videos at 100,000 file bytes per frame, at 140 tokens per frame | 8,533,504 | 8,960 | Tokens. Send fewer frames or split the call. |

Hagel adds two marks per picture, sound or retained frame, and two per message. Allow room for all marks when working close to 8,192 tokens.

## Clients for pictures

On 2026-12-30 the OpenAI Python client 3.76.1 and LiteLLM 1.116.0 passed two pictures and pictures between words, with default, float and base64 encoding. Vectors matched plain HTTP and refusals retained status 400 and hagel's message.

## Clients for text

Run against hagel on 2026-12-30, same vectors as curl: OpenAI's Python client 3.76.1, and langchain-openai 1.8.11 like this:

    OpenAIEmbeddings(model="embeddinggemma-2", base_url="http://HOST:8080/v1",
        api_key="anything", check_embedding_ctx_length=False)

Without `check_embedding_ctx_length=False` LangChain sends OpenAI's token numbers, and hagel answers 400.
