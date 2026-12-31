# Whole films, MP3 and other formats

hagel reads WAV and FLAC by itself, and films as single frames. For whole films, and for MP3, M4A, Ogg and WebM sound, build an image with FFmpeg in it. It takes a few minutes and needs the internet once.

Run the commands from the root of this repository.

## EmbeddingGemma 2 with films and sound

```sh
podman build -f Containerfile.ffmpeg -t localhost/hagel-films \
  --build-arg KINDS=mp4+sound \
  --build-arg HAGEL_IMAGE=ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1 .
```

```sh
podman run --rm -p 127.0.0.1:8080:8080 localhost/hagel-films
```

Then send a film of your own:

```sh
curl http://127.0.0.1:8080/v1/embeddings -d @- <<END
{"input": [{"role": "user", "content": [
  {"type": "video_url", "video_url": {
    "url": "data:video/mp4;base64,$(base64 -w0 film.mp4)"}}
]}]}
END
```

Sound is sent [as WAV is](../embeddinggemma-2/README.md#embed-sound). hagel looks at the file itself, so `format` does not matter.

## TinyASR with more kinds of sound

```sh
podman build -f Containerfile.ffmpeg -t localhost/hagel-speech \
  --build-arg KINDS=sound \
  --build-arg HAGEL_IMAGE=ghcr.io/air-gapped/hagel/tinyasr:0.1 .
```

```sh
podman run --rm -p 127.0.0.1:8080:8080 localhost/hagel-speech
```

```sh
curl http://127.0.0.1:8080/v1/audio/transcriptions \
  -F file=@speech.mp3
```

It also takes the first sound track of a film.

## Give it more memory

FFmpeg needs 400 MB beside the model. When you [set a limit](run.md), make it 2700 MiB for EmbeddingGemma 2 and 1400 MiB for TinyASR. With less than 2682 and 1336 they do not start.

## Choose what it reads

`KINDS` decides what is built in. A small FFmpeg has less that can go wrong.

- `mp4` reads H.264 and H.265 in MP4 and MOV.
- `all` also reads what older cameras make: AVI, MTS, MKV, VOB, DV and more. [Containerfile.ffmpeg](../Containerfile.ffmpeg) has the list.
- `sound` reads MP3, AAC, Opus and Vorbis, in M4A, MP4, MOV, Ogg and WebM.
- `mp4+sound` and `all+sound` read both.

The tests decode every kind but WMV3 and SVQ3, which no free encoder makes.

## What happens to a film

hagel takes one frame a second, 32 at most, as Google's own code does. A longer film gets its 32 frames spread evenly. In a film of two hours they lie almost four minutes apart, so cut it into parts if a short scene must be found. The sound is ignored.

| | At most |
|---|---|
| Length | two hours |
| Size in the call | just under 15 MB |
| Pixels | 4096×2304, lying or upright |
| Films at once | two calls, or one with one or two CPUs |
| Work on one call | 90 seconds, then 504 |

For a larger film, [let hagel fetch it](media.md). A large one without an index, such as a long MKV, can take too long to read and then gets 504.

## How safe it is

hagel starts FFmpeg anew for each piece of work, with a ceiling on memory and time. It cannot open files or reach the network. The kernel's Landlock helps with that where it is there, and the `start` line in the log says if it is.

To use FFmpeg without the image, build it the same way and set `HAGEL_FFMPEG` to its full path.

## Keep it up to date

FFmpeg is linked in, so nothing updates it for you. Follow its [security fixes](https://ffmpeg.org/security.html). When one comes, change the address and the checksum in `Containerfile.ffmpeg` and build again.

## Before you share the image

This is FFmpeg 9.1 under LGPL 2.1 or later, with no GPL or non-free parts. If you build or share it, you answer for the licence, and for any patents on the codecs where you are. Give the source and the build instructions with it: `/licenses/ffmpeg` in the image says where the source is and how it was built. Read [FFmpeg's guidance](https://ffmpeg.org/legal.html).
