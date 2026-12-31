# TinyASR

Speech to text in 75 languages, with word times and subtitles. You can name the language or let it be guessed.

## Use

[The front page](../README.md#start) has more on starting.

    podman run --rm --read-only --memory 1024m -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/tinyasr:0.1
    curl http://127.0.0.1:8080/v1/audio/transcriptions -F file=@speech.wav -F language=sv

It answers `{"text":"…"}`. The call is OpenAI's, with these fields:

| Field | Values |
|---|---|
| `file` | WAV or FLAC. With [FFmpeg](../docs/ffmpeg.md) also MP3, M4A, Ogg, WebM and the first sound track of an MP4 or WebM film. The bytes decide the kind |
| `language` | [a code](#languages), or left out |
| `response_format` | `json` (default), `text`, `srt`, `vtt`, `verbose_json` |
| `timestamp_granularities[]` | `word` or `segment`, only with `verbose_json` |
| `model` | `tinyasr`, or left out |

A `prompt`, a temperature other than 0 and `stream` get status 400. Every answer has the language in the `Content-Language` header.

    curl http://127.0.0.1:8080/v1/audio/transcriptions -F file=@speech.wav \
      -F response_format=verbose_json -F 'timestamp_granularities[]=word'

`verbose_json` gives `language`, `duration`, `segments` (`id`, `start`, `end`, `text`), `words` if you asked for them, and `unheard`. Times are seconds from the start.

`unheard` lists where TinyASR heard a voice for at least 1.4 seconds but found no words, even after trying again. `"unheard":[{"start":5.92,"end":11.82}]` tells you to listen to that part yourself. Shorter gaps and wrong words are not marked.

## Languages

    af am ar as az ba be bg bn bs ckb cs da de el en es et fa fi
    fr gu he hi hr hu hy id is it ja ka kk km kn ko ku ky lo lt
    lv mk ml mn mr ms my nl nn no or pa pl pt ro ru si sk sl sq
    sr sv ta te tg th tk tr tt uk ur uz vi yue zh

It also takes these variants.

    ar-EG ar-Levantine ar-Gulf ar-IQ ar-MA ar-DZ ar-TN ar-LY ar-SD ar-YE ar-MR
    hi-Deva mr-Deva ja-Hira ja-Kana ku-Kurmanji ku-Sorani no-Bokmål no-Nynorsk
    sr_latn uz-Latn uz-Latin-Russian uz-Cyrl zh-Hans zh-Hant

Upper or lower case does not matter, and of other codes the first part counts: `sv-SE` is `sv`. An unknown code gets status 400 with the whole list.

Without `language` it is guessed from up to 30 seconds of speech, also when there is little to go by. `HAGEL_LANGUAGES=sv,en,no` limits the guesses to those. The first of them is also the answer for silence, which else is `en`. A caller may still name any language.
The request log has `language` and `language_source`: `named`, `configured` (only one to choose from) or `guessed`.

## Limits

[The front page](../README.md#limits) says what a caller gets when a limit is reached.

| What | Limit |
|---|---|
| One call | 25 MB, about 13 minutes of WAV at 16 kHz mono. Send longer recordings as FLAC |
| Sound | 30 minutes, 8 to 192 kHz. Channels are averaged |
| FLAC, unpacked | 192 MB. Use 16 kHz mono for long recordings |
| Work on one call | 300 seconds, then status 400. Split long recordings on a slow machine |
| Calls held | 52 MB together, and 4 MB more for calls up to 1 MB |
| Answers | 8 MB each, 24 MB together |
| Calls waiting | 19, and 19 more for short ones. A short one waits 30 seconds at most, a long one 120 |
| Time to send a call | 60 seconds, and 5 without a byte |
| Time to read an answer | 60 seconds, and 10 without reading any of it |
| Open connections | 45, of which 5 are kept free |

It works on two calls at once, of which one can be long, or on one call with a single CPU. A call is short up to five seconds of WAV or FLAC. Short ones go first, until a long one has waited five seconds.

The time depends on the length and on how clear the speech is, since speech it misses is tried again. An early build took 9.4 seconds for ten minutes of English and 28 for thirty (2026-12-30, four cores of an Intel Core Ultra 9 285H, other work running).

## Build

[The front page](../README.md#build) has the steps. The program holds the 38 recognisers as one GGUF file, the language finder and the voice detector. [MODEL](MODEL) says where they come from, and `scripts/models.sh` fetches and converts them.

Some tests need recordings that are not in the repository, and print `SKIP` with the path without them. From [FLEURS](https://huggingface.co/datasets/google/fleurs/tree/70bb2e84b976b7e960aa89f1c648e09c59f894dd/data) take the WAV files named in [tests.blood](tests.blood) and [lid_test.blood](lid_test.blood), out of `audio/test.tar.gz` for `sv_se`, `en_us` and `cmn_hans_cn`, and put them in `known/recordings/` under `sv`, `en` and `zh`.
[test-burst.sh](test-burst.sh) sends 16 calls at once to a built program with FFmpeg.

## Thanks

The models are TinyASR's, published by Telegram, which does not make or endorse this program. See [THIRD-PARTY.md](THIRD-PARTY.md) and [NOTICE](NOTICE).
