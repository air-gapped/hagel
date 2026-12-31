# TinyASR

`POST /v1/audio/transcriptions` takes WAV or FLAC. The language is optional.
It selects one of 38 recognisers, cuts at pauses and returns text, timed
words or subtitles. Silence gives an empty transcript.

For MP3, M4A (AAC), Ogg and WebM (Opus or Vorbis), build
[an image with FFmpeg](../docs/ffmpeg.md#for-tinyasr) or point `HAGEL_FFMPEG` at such a build.
Upload the file as usual. The bytes decide the format. For MP4 or WebM films
TinyASR hears the first audio track. The same 30-minute limit applies.

## Start

    podman run --rm --read-only --memory 1024m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/tinyasr:0.1

[The front page](../README.md#start) has more on starting.

## Transcribe a recording

The default reply is JSON with one field, `text`.

    curl http://127.0.0.1:8080/v1/audio/transcriptions \
      -F file=@speech.wav -F model=tinyasr -F language=sv

For word times with the OpenAI Node.js client, use a local placeholder key.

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

`response_format` accepts `json`, `text`, `srt`, `vtt` and `verbose_json`.
All five return the code in the `Content-Language` header. The last also
returns it as `language`. Each segment has only `id`, `start`,
`end` and `text`. Word times need both fields:

    curl http://127.0.0.1:8080/v1/audio/transcriptions -F file=@speech.wav \
      -F response_format=verbose_json -F 'timestamp_granularities[]=word'


Times are seconds from the start. Only empty prompts, zero temperature
and non-streaming calls are supported.

`verbose_json` also returns `unheard`. Each entry marks a stretch where
TinyASR detected at least 1.4 seconds of voice but found no words even
after retries. Times run from the start of the recording and may include
pauses. For example, `"unheard":[{"start":5.92,"end":11.82}]` tells you
to listen again from 5.92 to 11.82 seconds. An empty list means no such
gap was found. Shorter gaps and words transcribed incorrectly can go
unmarked. The request log gives the total as `unheard_seconds` only
when positive, without the transcript.

## Languages

Omit `language` to let TinyLID choose the likeliest recogniser from up to
30 seconds of speech, starting at the first voice. It guesses even with
less than a second or low confidence. Silence gives empty text and `en`.

Set `HAGEL_LANGUAGES=sv,en,no` (`podman run -e HAGEL_LANGUAGES=sv,en,no …`) to limit guesses to those codes. The first
code then applies to silence. One code skips loading and running TinyLID.
An unknown code stops startup and lists the choices. The request log
records `language` and `language_source` (`named`, `configured` or `guessed`).

A caller may name any supported language, including one outside the list.
Case is ignored. Dialects and scripts such as
`zh-Hant` and `no-Nynorsk` (`nn`) take priority. Otherwise the first part
wins, so `sv-SE` gives `sv`. Unknown codes give HTTP 400 with
the startup list. English uses `en-ru-uk`, Bengali `gu-bn-pa-si-or-as`.

The model has 75 base codes.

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
| Calls in memory | 52 MB together plus 4 MB for calls of up to 1 MB |
| Work on one call | 300 seconds, then HTTP 400. Split long recordings on slow CPUs |
| Waiting | 19 places plus 19 for short calls. 30 seconds for short, 120 for long |
| Connections | 40 sustained, 5 spare. Send in 60 s with gaps up to 5 s, read in 60 s with gaps up to 10 s |

One thread runs one worker. Two or more run two, only one for long calls.
Recordings up to five seconds go first, until a longer one has waited five
seconds. FFmpeg inputs and FLAC without a sample count queue
as long. Pieces up to 25 s hear 2 s before and 1.52 s after. Missed speech
of at least 1.4 s gets another hearing.

`/metrics` reports `hagel_calls_total` and `hagel_seconds_total` (rounded
up per recording). See [hagel](../README.md) for settings, probes and logs.

## Time and memory

Earlier native build, four threads on CPUs 2–5 of a shared Intel Core Ultra
9 285H, one-minute load 14.1–15.2. Curl timed upload through final JSON on
loopback for 20 English clips repeated as 16 kHz mono FLAC.

| Speech | Alone | Three calls together |
|---|---:|---:|
| 5 seconds | 0.107 s | 0.125 s |
| 30 seconds | 0.477 s | — |
| 10 minutes | 9.35 s | 31.11 s |
| 30 minutes | 28.20 s | 23.59 s |

Concurrent calls started 150 ms apart, longest first. The second waited
23.43 s. The short call ran alongside the first.

Linux can reclaim clean model pages (46 of 359 MiB at peak). Switching
languages raised anonymous memory to 392 MiB. [deploy.yaml](deploy.yaml)
requests 448 MiB and limits memory to 1 GiB. With FFmpeg set the limit to at least 1400M.
The test allows 208 MB for buffers, 42 MB for sockets, 316 MB for decoding
and 320 MiB for recognition,
leaving over 160 MiB for the detector, runtime and other allocations.

## Build

With [Blood and musl](../README.md#build), run

    scripts/models.sh tinyasr
    ./build.sh tinyasr
    dist/tinyasr

The first line fetches 1.4 GB: 38 recognisers, which [the converter](converter/README.md) makes
into `models/tinyasr.gguf`, the language finder and the voice detector. The build checks all three
files against [MODEL](MODEL) and embeds them. No download is needed at runtime.

## Speech test

After building, run `HAGEL_FFMPEG=/path/to/static/ffmpeg ./tinyasr/test-burst.sh`
to send 16 concurrent 11-second uploads. The test uses the system `ffmpeg` to encode the M4A.

The weights in `models/` are required, but tests print `SKIP` with the missing
path if they need an absent FLEURS clip from `known/recordings/` or a speaker
change recording from `known/gone/` (`da-1.wav` or `ru-1.wav`).

From [FLEURS](https://huggingface.co/datasets/google/fleurs/tree/70bb2e84b976b7e960aa89f1c648e09c59f894dd/data)
extract the WAVs named in [tests.blood](tests.blood) and [lid_test.blood](lid_test.blood) from
`{sv_se,en_us,cmn_hans_cn}/audio/test.tar.gz` into
`known/recordings/{sv,en,zh}/` respectively. Run `blood test --release -k FLEURS`.
