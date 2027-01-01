# TinyASR

Turns speech into text in 75 languages, with subtitles and the time of each word. The API is OpenAI's.

## Start it

```sh
podman run --rm -p 127.0.0.1:8080:8080 ghcr.io/air-gapped/hagel/tinyasr:0.1
```

For Kubernetes, memory and settings, see [Run it for real](../docs/run.md).

## Turn a recording into text

`speech.wav` is a recording of your own, in WAV or FLAC. For MP3, M4A, Ogg, WebM and films, [add FFmpeg](../docs/ffmpeg.md).

```sh
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@speech.wav
```

The answer is `{"text":"…"}`. If your client sends the name of a model, it must be `tinyasr`.

## Choose the language

TinyASR guesses the language from up to 30 seconds of speech. If you know it, say so:

```sh
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@speech.wav -F language=en
```

If it is one of a few, list them, and TinyASR guesses among those:

```sh
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@speech.wav -F 'languages[]=sv' -F 'languages[]=en'
```

A list of one is the same as `language`. Send `language` or the list, not both.

The `Content-Language` header of the answer says which language it was.

If your recordings are only in a few languages, start TinyASR with `-e HAGEL_LANGUAGES=sv,en,no`. It then guesses among those. When it hears no speech it takes the first, or `en` if you have not set this. A caller can still name or list any language.

## Name words to listen for

Names of people, products and places are often heard as other words. List those you expect:

```sh
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@tinyasr/speech/sv.wav -F language=sv \
  -F 'keywords[]=ljudredigering' -F 'keywords[]=originalmanus'
```

Each is a word or a phrase, and a hint, not a promise: it can still be missed, or be written in place of a word that sounds like it. So list only what you expect to hear, in the form that is spoken: `Auckland` seldom helps with `Aucklands`. It is written with the capitals you give it.

In Swedish and English a form with a plain ending is left as it was heard: with `American` in the list, a spoken `America` stays `America`.

A call takes at most 10 keywords of at most 100 characters each, on one line and without `<` and `>`. Common words and letters the language does not use change nothing. `prompt` is not supported.

## Get the text while it works

With `stream=true` each sentence comes as soon as it is heard, so you need not wait for the end of a long recording.

```sh
curl -N http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@speech.wav -F stream=true
```

The answer is OpenAI's events, one or more for each sentence and one at the end with the whole text:

```text
data: {"type":"transcript.text.delta","delta":"First sentence."}
data: {"type":"transcript.text.done","text":"First sentence. …", …}
```

This works only with the format `json`. If something goes wrong after the first sentence, an event with `error` says what.

## Write while somebody speaks

Words come while the speech goes on, about a second after they are said. When a sentence ends, TinyASR hears it once more and sends the final text, which replaces them.

This is OpenAI's realtime transcription over WebSocket, at `ws://127.0.0.1:8080/v1/realtime`. This example sends a file as if somebody spoke it. It takes sound as 24 kHz mono, 16 bits, without a header:

```sh
ffmpeg -i tinyasr/speech/sv.wav -ar 24000 -ac 1 -f s16le speech.pcm
```

```sh
pip install "openai[realtime]"
```

```python
import asyncio, base64
from openai import AsyncOpenAI

client = AsyncOpenAI(base_url="http://127.0.0.1:8080/v1", api_key="none")

async def main():
    async with client.realtime.connect(extra_query={"intent": "transcription"}) as talk:
        await talk.session.update(session={"type": "transcription", "audio": {"input": {
            "transcription": {"model": "tinyasr", "language": "sv"}}}})

        async def send():
            with open("speech.pcm", "rb") as sound:
                while piece := sound.read(4800):  # 0.1 s
                    await talk.input_audio_buffer.append(audio=base64.b64encode(piece).decode())
                    await asyncio.sleep(0.1)  # as fast as somebody speaks
            await talk.input_audio_buffer.commit()  # finish the last sentence
            await talk.input_audio_buffer.clear()  # answered last of all

        sending = asyncio.create_task(send())
        async for event in talk:
            if event.type.endswith("transcription.delta"):
                print(event.delta, end="", flush=True)
            elif event.type.endswith("transcription.completed"):
                print("\n=", event.transcript)
            elif event.type == "error":
                print("\n!", event.error.message)
            elif event.type == "input_audio_buffer.cleared":
                break

asyncio.run(main())
```

- **Name the language** if you know it. If more than one may be heard, name them all: `"languages": ["sv", "en"]`. Speech or song in a language you have not named often gives an empty text. Each sentence with at least 2 seconds of speech is then written in the one that fits. The words written while it is spoken can still be in the language before. With no language named, it is guessed from the first 2 seconds of speech and kept for the whole talk. Sentences that end before that can come in a wrong language.
- **Keywords** work as for a file: `"keywords": ["ljudredigering", "originalmanus"]` beside `languages`. They help the final text only, not the words written while it is spoken. A new list replaces the old one and an empty list takes it away.
- **A sentence ends** at a full stop, question mark or exclamation mark with more speech after it, after a silence, or after 15 seconds. With `turn_detection` set to `null`, only `commit` and the 15 seconds end it. When the sound is over, send `commit`, or the last sentence gets no final text until silence follows.
- **`silence_duration_ms`** can be from 1600 to 15000; less is taken as 1600, more is refused. `session.updated` says what is really used.
- **Not taken**: other sound than 24 kHz PCM, `semantic_vad`, noise reduction and `prompt`. Each gets an error that names the field.
- **At most 8 talks** at once, each up to 60 minutes. One too many gets a 503 with `Retry-After` before the socket opens.
- **A talk is closed** after 60 seconds without a message, and after 5 minutes without speech. So send the silence too when the microphone is muted; a ping is not enough.
- **Give it 2 threads or more** if files come at the same time. With one thread a long file can hold a talk up until it is closed.

## Get subtitles

```sh
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@speech.wav -F response_format=srt
```

Use `vtt` for WebVTT, and `text` for the text alone.

## Get the time of each word

```sh
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@speech.wav \
  -F response_format=verbose_json \
  -F 'timestamp_granularities[]=word'
```

The answer has `segments` and `words`, with `start` and `end` in seconds.

## See what it missed

`verbose_json` also has `unheard`: the places where TinyASR heard a voice but found no words. Listen to those yourself.

```json
{"unheard": [{"start": 5.92, "end": 11.0}]}
```

Every answer, in any format, has the sum of them in seconds in the `X-Unheard-Seconds` header. In a stream it is `unheard_seconds` in the last event. Each place starts and ends with voice, and a pause of 1.4 seconds or more divides it. Gaps under 1.4 seconds and wrong words are not marked.

## What fits in a call

A recording can be 30 minutes long, and a call 25 MB. That is about 13 minutes of WAV at 16 kHz mono, so send longer recordings as FLAC in that form.

TinyASR works on two calls at once, of which one can be longer than five seconds. With a single CPU it works on one. Short calls go first, but a long one never stands back for more than five seconds. Only WAV and FLAC can count as short.

`prompt` and a temperature other than 0 get status 400.

## How fast it is

Six minutes of speech took 11 seconds in Swedish, 12 in Danish and 7 in Russian. Measured on 2026-12-31, on four performance cores of an Intel Core Ultra 9 285H. Unclear speech takes longer, since TinyASR tries again where it finds no words.

## Languages

```text
af am ar as az ba be bg bn bs ckb cs da de el en es et fa fi
fr gu he hi hr hu hy id is it ja ka kk km kn ko ku ky lo lt
lv mk ml mn mr ms my nl nn no or pa pl pt ro ru si sk sl sq
sr sv ta te tg th tk tr tt uk ur uz vi yue zh
```

Some have variants:

```text
ar-EG ar-Levantine ar-Gulf ar-IQ ar-MA ar-DZ ar-TN ar-LY ar-SD
ar-YE ar-MR hi-Deva mr-Deva ja-Hira ja-Kana ku-Kurmanji
ku-Sorani no-Bokmål no-Nynorsk sr_latn uz-Latn
uz-Latin-Russian uz-Cyrl zh-Hans zh-Hant
```

Of other codes the first part counts, so `sv-SE` is `sv`. An unknown code gets status 400 with the whole list.

## Where it comes from

The models are TinyASR's, published by Telegram, which does not make or endorse this program. [MODEL](MODEL) names the exact files, and [THIRD-PARTY.md](THIRD-PARTY.md) says what we adapted.

To build the program yourself, see [Build and change it](../docs/build.md).
