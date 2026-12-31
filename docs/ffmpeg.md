# FFmpeg for EmbeddingGemma 2 and TinyASR

Ordinary hagel images contain no
FFmpeg. You need this for whole films, and for MP3, M4A, Ogg and WebM sound.
Run rootless Podman from the project root. Only the build stage needs a
compiler and Internet access.

## For EmbeddingGemma 2, films and sound

```sh
podman build -f Containerfile.ffmpeg --build-arg KINDS=mp4+sound --build-arg HAGEL_IMAGE=ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1 -t localhost/hagel-films .
podman run --rm --read-only --read-only-tmpfs=false --memory 2700m -p 127.0.0.1:8080:8080 localhost/hagel-films
```

## For TinyASR

```sh
podman build -f Containerfile.ffmpeg --build-arg KINDS=sound --build-arg HAGEL_IMAGE=ghcr.io/air-gapped/hagel/tinyasr:0.1 -t localhost/hagel-speech .
podman run --rm --read-only --read-only-tmpfs=false --memory 1400m -p 127.0.0.1:8080:8080 localhost/hagel-speech
```

## What each build reads

`KINDS=mp4`, the default, reads H.264 and H.265 in MP4, without sound.
For films from older cameras use `KINDS=all`. This adds MJPEG in AVI or MOV, H.264 in
MTS or MKV, MPEG-4 Part 2 and H.263 in the MP4 family, DV and SVQ3 in MOV,
WMV3 in ASF, and MPEG-2 video in MKV or VOB. Neither build decodes audio.

`KINDS=sound`, `mp4+sound` and `all+sound` decode MP3, AAC in M4A/MP4/MOV and Opus or Vorbis in Ogg and WebM.
Hagel reads WAV and FLAC itself. For other files it counts 16 kHz mono samples
from the first audio track and stops the child at the first excess byte.

The new image runs as user 65532 and sets HAGEL_FFMPEG=/ffmpeg.
Only the runtime can make the root filesystem read-only. Keep the run flags.
Outside the image, set HAGEL_FFMPEG to the absolute path of a static
executable built this way. For video, Hagel starts it once for each frame it picks
from an H.264 or H.265 MP4 or MOV, gives it the film as a memory file and
reads the RGB frame from a pipe.
Film builds can also list video packets with framecrc.

With `HAGEL_FFMPEG`, TinyASR needs at least 1,400,000,000 bytes (`1400M`).
EmbeddingGemma 2 needs 2,811,724,800 bytes (2300 MiB plus 400 MB). Set `2700Mi`
for a four-CPU media pod. Both check inherited cgroup v2 limits at startup.

## Building and sharing

This build uses FFmpeg 9.1 under LGPL 2.1 or later. It has no network,
GPL or non-free components. See /licenses/ffmpeg for the licence,
configure command, exact source URL and SHA-256. If you build or share it,
you are responsible for licence compliance and for any codec patent rights
where you operate. When distributing the binary, provide the corresponding
source and build instructions. Read [FFmpeg's guidance](https://ffmpeg.org/legal.html).

The binary is static. Follow [security fixes](https://ffmpeg.org/security.html).
When FFmpeg fixes a fault, verify the [new release](https://ffmpeg.org/download.html),
update the archive URL and checksum, rebuild and redeploy the image.
