# Pictures, sound and video over HTTP

What hagel will speak when it takes more than text, and why. Read on 2026-12-30 from documentation and code; the form itself has not been run yet.
hagel takes only text today.

## The form

    POST /v1/embeddings
    {"model": "embeddinggemma-2",
     "input": [{"role": "user", "content": [
       {"type": "text", "text": "a red boat"},
       {"type": "image_url", "image_url": {"url": "data:image/png;base64,iVBO…"}}]}]}

One input gives one vector. It may mix kinds, and their order counts. The answer is the one OpenAI defines.

- **Why this one:** by their code, both OpenAI clients, LiteLLM, vLLM and llama.cpp let it through unchanged. No other form does.
  vLLM needs `role`; LiteLLM refuses a call without `input`.
- **Sound:** `{"type": "input_audio", "input_audio": {"data": "UklG…", "format": "wav"}}`.
- **Video:** a list of pictures, `data:video/jpeg;base64,` with commas between them, as vLLM reads it. hagel has no way to open an MP4 file.

## Left out, and said so with status 400

| | Why |
|---|---|
| More than one input with media in a call | vLLM makes one vector of two, llama.cpp makes two |
| Web addresses for media | hagel never calls out |
| vLLM's `messages` without `input` | LiteLLM stops it on the way |
| Bare `{"text", "image"}` as SGLang and Ollama take it | those two do not agree with each other either |
| Sound over 30 seconds, more than 32 pictures as video | Google's code silently cuts the rest; its card says 327 seconds and 58 pictures |

## The standard

OpenAI's [/v1/embeddings](https://developers.openai.com/api/reference/resources/embeddings/methods/create) has five fields:
`input`, `model`, `dimensions`, `encoding_format`, `user`. `input` is text or token numbers. There is no place for media.
OpenAI's Python client does not check, so a caller can put objects in `input`. The types in an editor will complain.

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

## Clients for text

Run against hagel on 2026-12-30, same vectors as curl: OpenAI's Python client 3.76.1, and langchain-openai 1.8.11 like this:

    OpenAIEmbeddings(model="embeddinggemma-2", base_url="http://HOST:8080/v1",
        api_key="anything", check_embedding_ctx_length=False)

Without `check_embedding_ctx_length=False` LangChain sends OpenAI's token numbers, and hagel answers 400.
