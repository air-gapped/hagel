# EmbeddingGemma 2

An 8-bit model. The media build takes text, pictures, sound and video frames.

## Use

Start the image. It is the media build, for all the calls below. [The front page](../README.md#start) has more on starting.

    podman run --rm --read-only --memory 2300m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1

    curl http://127.0.0.1:8080/v1/embeddings -d '{"input": ["a text", "more"]}'

`POST /v1/embeddings` takes OpenAI's fields.

| Field | Values |
|---|---|
| `input` | Text, a list of texts, or token numbers |
| `dimensions` | 768, 512, 256, 128 |
| `encoding_format` | float, base64 |

Send PDF pages as PNG or JPEG. Another name than `embeddinggemma-2` in `model` gets status 404. The model name is optional, and there is no login.
Token numbers must come from this model's own tokenizer. They get status 400 without its first (2) and last (1) token. LangChain's `OpenAIEmbeddings` sends OpenAI's numbers unless told otherwise. Set `model="embeddinggemma-2"` and `check_embedding_ctx_length=False`.
Put the model's task words first. Use `task: search result | query: ` for a question and `title: none | text: ` for a document. Replace `none` with its title if it has one.
For example:

    curl http://127.0.0.1:8080/v1/embeddings -d '{"input": ["task: search result | query: When does the library open?", "title: none | text: The library opens at nine.", "title: none | text: The boat is red."]}'

Every embedding has length one, so the dot product of two says how near they are: the higher, the nearer. Here the question and the right text give 0.91, the question and the other text 0.61.
Hagel ignores fields it does not know and lists up to three of their names in `unknown_fields` in the request log.

LiteLLM refuses `dimensions` for this model on its own. Pass `extra_body={"dimensions": 128}` to `litellm.embedding`, or send `"extra_body":{"dimensions":128}` in a call to the LiteLLM proxy.

## Limits

| What | Limit |
|---|---|
| Text in one input | 8,192 tokens and 131,072 bytes |
| Body of one call | 8 MB, or 20 MB in the media build |
| Bodies coming in, waiting and being worked on | 80 MB, with 16 MB more for calls under 64 KB |
| Answers from before work begins until the last byte is read | 84 MB, with 16 MB more for answers under 64 KB |
| Calls waiting or being worked on | 80 in all for calls of at most 1 KB. 64 for longer ones, not counting the short ones that wait when there are two threads or more |
| Time in the queue | 30 seconds, 120 for long text calls, 300 for pictures, sound or video |
| Time to send a call | 5 seconds without a byte, 30 seconds for the whole call |
| Tokens in one call | 300,000. More gets status 400 before any work |
| Time to read an answer | 60 seconds for the whole answer, 10 seconds without reading any of it. Its last 128 KB may take longer |
| Open connections | 256, more than three times what the 80 calls need |

Any body over 1 KB counts as long. In the media build, a second opening brace also makes it long, even in a text string. With four sound calls ahead of it, a short text waited 12.6 seconds on one CPU and 0.3 on two.
With one thread, long calls can be turned away while many short ones come.
When the caller hangs up or closes its sending side, work stops before the next layer of the model.
When hagel is told to stop, it takes no new calls and gives the ones it has 20 seconds. A longer one, such as a call with many pictures or a long video, is cut off then. Send it again.

Behind a proxy that keeps connections open, hagel closes an idle one after 30 seconds. It may close one sooner above 224 open connections. Let the proxy close its own idle ones before that and try again on a closed one.
Above 224 open connections, a proxy has to reconnect now and then. Some 250 callers who never finish a call can get slow uploads of others cut off. Quick calls and `/health` still get through.

## Media addresses

Set `HAGEL_MEDIA_HOSTS` to allow exact network hosts. For example, `store.example` allows HTTPS,
while `http://store.example` allows HTTP. AWS-LC does the encryption.
**Blood's binding to it is unaudited.** See [media by address](../docs/media.md)
for certificates, signed URLs and limits.

Addresses are off by default. To allow local files, start the media server with
`HAGEL_MEDIA_PATH=/media`. Only ordinary files below that directory can be read.
Use an absolute, percent-encoded name. A link must stay inside the directory.
Anything mounted inside it can be read too.

    {"type":"image_url","image_url":{"url":"file:///media/a%20boat.jpg"}}
    {"type":"audio_url","audio_url":{"url":"file:///media/bird.flac"}}
    {"type":"video_url","video_url":{"url":"file:///media/holiday.mov"}}

The limit is 15 MB per picture or sound. With `HAGEL_FFMPEG`, an `audio_url` can
use up to the 64 MiB total media budget. Films need `HAGEL_FFMPEG`
and can use any format supported by that decoder in the folder. HTTP and HTTPS films
need an indexed H.264 or H.265 MP4 or MOV. See [reading pieces](video.md#reading-pieces).

## Pictures

From the checkout, this prints `768`, the length of one embedding. Set `picture` to your PNG. The calls with `--json` need curl 7.82 or newer.

    picture=embeddinggemma-2/tests/pictures/exact.png
    curl -fsS http://127.0.0.1:8080/v1/embeddings --json @- <<END | jq '.data[0].embedding | length'
    {"input": [{"role": "user", "content": [
      {"type": "text", "text": "a red house"},
      {"type": "image_url", "image_url": {"url": "data:image/png;base64,$(base64 -w0 "$picture")"}}]}]}
    END

- Send a PNG, JPEG, WebP or GIF in the call. Hagel uses the first picture of a GIF. It turns a picture upright by its EXIF mark.
- One message per call, with up to 8 pictures and words in any order.
- A picture may hold 25,000,000 pixels, or 12,500,000 with 16 bits a colour, and no side over 65,535. It costs up to 282 of the 8,192 tokens. `usage` counts them.
- Large or small, a picture takes about 6 seconds with four CPUs of an Intel Core Ultra 9 285H, and about 22 with four CPUs of a busy server from 2017, whose processor does AVX2 in two halves. A large picture can use up to 250 MB while it is worked on, its call included.
- On four CPUs hagel works on three picture calls at once and gets through 8 to 12 pictures a minute. Allow the queue wait plus time for the work in your client and proxy. Shutdown can cut the wait short.
- A call with a picture always counts as long. Hagel adds no task words.

## Sound

Set `sound` to a local WAV file. The supplied reference clip works from the checkout.

    sound=embeddinggemma-2/tests/sound/first.wav
    curl -fsS http://127.0.0.1:8080/v1/embeddings --json @- <<END
    {"input":[{"role":"user","content":[
      {"type":"input_audio","input_audio":{"data":"$(base64 -w0 "$sound")","format":"wav"}}
    ]}]}
    END

- One sound up to 30 seconds per message. WAV and FLAC (8 to 192 kHz) work directly. Set `format` to `wav` or `flac`.
- For MP3, M4A (AAC), Ogg and WebM (Opus or Vorbis), set `HAGEL_FFMPEG` to the absolute path of a [static build with sound](../docs/ffmpeg.md). The bytes decide the format. All sound becomes 16 kHz mono.
- The sample rate converter closely matches Google's reader.
- Sound, words and pictures can share one message in caller order. Sound costs up to 750 tokens and two boundary marks, all counted in `usage` and the 8,192-token limit.
- A call with sound counts as long.
- Ten seconds of 16 kHz mono WAV took about 1.3 seconds on four performance cores of an Intel Core Ultra 9 285H and 2.7 seconds on one. Calls ran one at a time over loopback HTTP in a running native release server on a nearly idle machine.

## Video

Whole films are off by default. The ordinary image has no ffmpeg. Start the media build with
`HAGEL_FFMPEG=/full/path/to/ffmpeg dist/hagel-media`. Use a static build (`/ffmpeg` in the video image).

    {"type":"video_url","video_url":{"url":"data:video/x-msvideo;base64,…"}}

The small build takes H.264 and H.265 in MOV and MP4. The full build also takes AVI, MTS, MKV, WMV
and other camera formats. Hagel skips marked covers and sound, samples once per second and
keeps up to 32 evenly spaced pictures. Each film may last 7,200 seconds and hold 432,000 packets,
whether sent inline, from a folder or by address. In a film of two hours the 32 pictures lie
almost four minutes apart, so cut a long film into parts if a short scene must be found.

Each picture may cover up to 4096×2304 pixels. The ffmpeg packet list is limited to 46 MiB.
The body limit is 20,000,000 bytes. Give a four-CPU video pod 2700 MiB.
See [video limits and selection](video.md#sending-a-film).

To choose the frames yourself, send JPEGs in playback order, all the same size after turning upright.
This always works without ffmpeg. Longer lists are sampled uniformly down to 32, keeping both ends.

    {"type":"video_url","video_url":{"url":"data:video/jpeg;base64,FRAME1,FRAME2"}}

Each retained frame uses up to 140 tokens plus two marks within the 8,192-token limit.
Frames count separately from still pictures. See [media over HTTP](media-over-http.md) for client support.

## Log and metrics

The request log counts texts, pictures and tokens. It leaves out the text, pictures and embeddings.

    {"time":"…","level":"info","msg":"request","request_id":3,"method":"POST","path":"/v1/embeddings","status":200,"ms":28.7,"wait_ms":0.9,"texts":2,"tokens":10,"longest":5,"dimensions":256,"encoding":"float"}

Prometheus metrics include the numbers of tokens, texts and pictures.

## Build and deploy

Built by yourself, the program is `dist/hagel` for text or `dist/hagel-media` for media. With arguments it prints one line of JSON per text: `dist/hagel "a text" "more"`.

`scripts/models.sh embeddinggemma-2` fetches `embeddinggemma-2-Q8_0.gguf` (309,855,456 bytes) and, for the media build, `mmproj-embeddinggemma-2-Q8_0.gguf` (554,821,056 bytes) from [ggml-org/embeddinggemma-2-GGUF](https://huggingface.co/ggml-org/embeddinggemma-2-GGUF) into `models/` at the workspace root. `blood test` needs both.

    scripts/awslc.sh                                                    # once, dist/awslc-musl
    BLOOD_MUSL_SYSROOT=/path/to/musl ./build.sh embeddinggemma-2        # dist/hagel
    BLOOD_MUSL_SYSROOT=/path/to/musl ./build.sh embeddinggemma-2 media  # dist/hagel-media

`scripts/awslc.sh` makes AWS-LC, which fetches media over HTTPS, with Podman and the internet in about a minute.

Use `./image.sh embeddinggemma-2` for the text image or `./image.sh embeddinggemma-2 media` for the image with both model files.
Apply [deploy.yaml](deploy.yaml) to run the media image with a Deployment, a Service and a NetworkPolicy that lets nothing out.

## Measured

2026-12-30, on an Intel Core Ultra 9 285H, a question of 12 tokens, eight requests at a time:

| One container with | requests a second |
|---|---|
| 1 CPU | 19 |
| 2 CPU | 33 |
| 4 CPU | 64 |

It works on as many requests at a time as it has CPUs, so one large container answers about as much as many small ones. A lone long text gets all the CPUs. The longest text, 8,192 tokens, takes 280 MB. Three of them at once take 820 MB and are the most that 4 CPUs work on together. With more CPUs, hagel starts no more long calls at once than the container's memory limit has room for, and its `start` line says how many. That leaves out the model file in the shared file cache, about 210 MB as Podman counted it.

## Files

| File | Holds |
|---|---|
| `tokens.blood` | text to token numbers |
| `gemma.blood` | the model itself, layer by layer |
| `pictures.blood` | a picture in a request: its kind, size and way up |
| `vision.blood` | the model's part that sees: a picture to tokens |
| `parts.blood` | the ordered parts of a media message |
| `sound.blood`, `hearing.blood` | turning samples into a spectrum and then tokens |
| `serve.blood`, `main.blood` | HTTP, and the start |
| `limits.blood` | how much comes in at a time, and the queue |
| `log.blood` | what the program writes in the log |

## Thanks

The model is Google's, under [Apache 2.0](LICENSE). See the [model note](MODEL). The order of the sums was learnt from [embeddinggemma.c](https://github.com/QuixiAI/embeddinggemma.c) (MIT). The known answers in `tests/known.json` come from there and were made with llama.cpp. Those in `tests/pictures.json` were made with Google's own code in transformers.
