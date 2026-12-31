# FFmpeg for EmbeddingGemma 2 and TinyASR

Ordinary hagel images contain no
FFmpeg. Start with a local x86-64 **media** image that supports video files.
Use its tag in place of the example below. Run rootless Podman from the
project root. Only the build stage needs a compiler and Internet access.

```sh
podman build -f Containerfile.ffmpeg --build-arg HAGEL_IMAGE=ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1 -t localhost/hagel-mp4 .
podman run --rm --read-only --read-only-tmpfs=false -p 127.0.0.1:8080:8080 localhost/hagel-mp4
```

The default `--build-arg KINDS=mp4` reads H.264 and H.265 in MP4.
For films from older cameras, add `--build-arg KINDS=all` to the build command
and use a different local tag. This adds MJPEG in AVI or MOV, H.264 in
MTS or MKV, MPEG-4 Part 2 and H.263 in the MP4 family, DV and SVQ3 in MOV,
WMV3 in ASF, and MPEG-2 video in MKV or VOB. Neither build decodes audio.

For TinyASR use its image as `HAGEL_IMAGE` and add `--build-arg KINDS=sound`.
For the media server use `KINDS=mp4+sound` or `KINDS=all+sound` to keep film support.
These builds decode MP3, AAC in M4A/MP4/MOV and Opus or Vorbis in Ogg and WebM.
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
