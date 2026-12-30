# MP4 input for EmbeddingGemma 2

MP4 is off when HAGEL_FFMPEG is unset. Ordinary hagel images contain no
FFmpeg. Start with a local x86-64 **media** image that supports MP4.
Use its tag in place of the example below. Run rootless Podman from the
project root. Only the build stage needs a compiler and Internet access.

```sh
podman build -f Containerfile.ffmpeg --build-arg HAGEL_IMAGE=ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1 -t localhost/hagel-mp4 .
podman run --rm --read-only --read-only-tmpfs=false -p 127.0.0.1:8080:8080 localhost/hagel-mp4
```

The new image runs as user 65532 and sets HAGEL_FFMPEG=/ffmpeg.
Only the runtime can make the root filesystem read-only. Keep the run flags.
Outside the image, set HAGEL_FFMPEG to the absolute path of a static
executable built this way. Hagel starts it once for each frame it picks
from an H.264 or H.265 MP4 or MOV, gives it the film as a memory file and
reads the RGB frame from a pipe. Give a four-CPU pod 2700 MiB.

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
