# TinyASR

Send a WAV or FLAC recording and its language to `POST /v1/audio/transcriptions`.
The server chooses one of 38 recognisers in a single model file, cuts long recordings
at pauses and returns text, timed words or subtitles. Silence gives an empty transcript.

## Build and run

Make `models/tinyasr.gguf` with [the converter](converter/README.md).
Put the uncompressed Silero detector in `models/silero_vad.onnx`.
[MODEL](MODEL) gives the sources and checksums. From the workspace root with
[Blood and musl](../README.md#build) set up, run

    ./build.sh tinyasr
    dist/tinyasr &

## Transcribe a recording

With curl, send a multipart form. The default JSON answer has one field, `text`.

    curl http://127.0.0.1:8080/v1/audio/transcriptions \
      -F file=@speech.wav -F model=tinyasr -F language=sv

With the OpenAI client for Node.js, ask for word times like this.
The local server ignores the API key.

```js
import OpenAI from "openai"
import { createReadStream } from "node:fs"

const client = new OpenAI({ baseURL: "http://127.0.0.1:8080/v1", apiKey: "local" })
const result = await client.audio.transcriptions.create({
  file: createReadStream("speech.wav"),
  model: "tinyasr",
  language: "sv",
  response_format: "verbose_json",
  timestamp_granularities: ["word"]
})
console.log(result.text, result.words)
```

Set `response_format` to `json`, `text`, `srt`, `vtt` or `verbose_json`.
The last includes timed segments. With curl, add `-F 'timestamp_granularities[]=word'`
to that format for word times too. JSON times are seconds from the start.
Only an empty prompt, zero temperature and no streaming are supported.

## Languages

The server needs one language per recording. Case is ignored. A matching dialect
or script wins, so `zh-Hant` selects traditional Chinese and `no-Nynorsk` selects
Nynorsk (`nn`). Otherwise the part before the first hyphen decides.
For example, `sv`, `SV` and `sv-SE` all choose Swedish. A missing or unknown
language gives HTTP 400 with the same list of codes as the startup log.

The supplied model has 75 base codes.

    af am ar as az ba be bg bn bs ckb cs da de el en es et fa fi
    fr gu he hi hr hu hy id is it ja ka kk km kn ko ku ky lo lt
    lv mk ml mn mr ms my nl nn no or pa pl pt ro ru si sk sl sq
    sr sv ta te tg th tk tr tt uk ur uz vi yue zh

It also accepts these spellings and variants.

    ar-EG ar-Levantine ar-Gulf ar-IQ ar-MA ar-DZ ar-TN ar-LY ar-SD ar-YE ar-MR
    hi-Deva mr-Deva ja-Hira ja-Kana ku-Kurmanji ku-Sorani no-Bokmål no-Nynorsk
    sr_latn uz-Latn uz-Latin-Russian uz-Cyrl zh-Hans zh-Hant

## Limits

| What | Most |
|---|---|
| Whole multipart call, including fields | 25 MB (25,000,000 bytes) |
| Text fields | 64 of 8,192 bytes each, part headers up to 8,192 bytes |
| Sound | 30 minutes at 8,000 to 192,000 Hz, all channels averaged |
| FLAC expansion | 192 MB for decoded PCM and mono floats together. Use 16 kHz mono for long recordings |
| Answer | 8 MB each, 24 MB together |
| Calls in memory | 52 MB together plus 1 MB for small requests |
| Waiting | Four places plus four for short calls. 30 seconds for short, 120 for long |
| Connections | 24. Send within 60 seconds with no pause over 5, read within 60 with no pause over 10 |

Recordings up to five seconds go first. A FLAC without a sample count joins the long queue. With two or more threads one call can run beside a long one. On one thread the next call waits for the current one. The detector looks for pauses to cut pieces of up to 25 seconds. Each can hear two seconds before and 1.52 seconds after it. Speech missed for at least 1.4 seconds gets another hearing.

`/metrics` counts completed recordings in `hagel_calls_total` and their seconds rounded up per recording in `hagel_seconds_total`. See [hagel](../README.md) for settings, probes and logs.

## Time and memory

We joined 20 English recordings in order, repeated them and cut 16 kHz mono
FLACs to length. These are single curl calls from upload through the last
byte of the JSON answer on loopback. The native release server ran with four
threads on CPUs 2–5 of an Intel Core Ultra 9 285H. The machine was shared.
Its one-minute load average ranged from 14.1 to 15.2 at request boundaries.

| Speech | Alone | Three calls together |
|---|---:|---:|
| 5 seconds | 0.107 s | 0.125 s |
| 30 seconds | 0.477 s | — |
| 10 minutes | 9.35 s | 31.11 s |
| 30 minutes | 28.20 s | 23.59 s |

For the last column we started the 30-minute, 10-minute and five-second
calls 150 ms apart in that order. The second long call spent 23.43 seconds
in the queue. The short call ran alongside the first.

Linux recorded a peak resident size of 359 MiB. The two read-only mappings
held about 46 MiB of GGUF pages at that point, leaving about 313 MiB.
The system can discard clean model pages and read them back. We count
everything else against the pod, including the detector and audio buffers.
An earlier run peaked at 391 MiB including the model.

[deploy.yaml](deploy.yaml) requests 384 MiB to leave room above the measured
working memory. The 1 GiB limit also covers calls larger than those tested.
The memory test budgets 202 MB for request and reply buffers, 23 MB for
connections, 316 MB for both decoders and 320 MiB for recognition
(256 MiB for a long piece and 56 MiB for a short one). That leaves over
180 MiB for the runtime, detector and other allocations.

## Test the server

With the local `known/recordings/{sv,en,zh}` fixtures, curl, jq and ffmpeg,
run `./tinyasr/test.sh` from the workspace root after building. It starts
its own server and checks transcripts, word times, subtitles, switching
languages and a caller hanging up.
