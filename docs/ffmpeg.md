# An image with FFmpeg

For whole films, and for MP3, M4A, Ogg and WebM sound. The ordinary images hold no FFmpeg, so you add it to one of them. Run this from the project's root. It needs the internet once.

For EmbeddingGemma 2, films and sound:

    podman build -f Containerfile.ffmpeg --build-arg KINDS=mp4+sound --build-arg HAGEL_IMAGE=ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1 -t localhost/hagel-films .
    podman run --rm --read-only --read-only-tmpfs=false --memory 2700m -p 127.0.0.1:8080:8080 localhost/hagel-films

For TinyASR:

    podman build -f Containerfile.ffmpeg --build-arg KINDS=sound --build-arg HAGEL_IMAGE=ghcr.io/air-gapped/hagel/tinyasr:0.1 -t localhost/hagel-speech .
    podman run --rm --read-only --read-only-tmpfs=false --memory 1400m -p 127.0.0.1:8080:8080 localhost/hagel-speech

FFmpeg takes 400 MB beside the server, which is why the limits are higher than without it. EmbeddingGemma 2 does not start with less than 2682 MiB, and TinyASR not with less than 1336 MiB.

## What each build reads

| `KINDS` | Reads |
|---|---|
| `mp4` (default) | H.264 and H.265 in MP4 and MOV |
| `all` | also what older cameras make: MJPEG in AVI or MOV, H.264 in MTS or MKV, MPEG-4 Part 2 and H.263 in the MP4 family, DV and SVQ3 in MOV, WMV3 in ASF, MPEG-2 in MKV or VOB |
| `sound` | MP3, AAC in M4A, MP4 and MOV, Opus and Vorbis in Ogg and WebM |
| `mp4+sound`, `all+sound` | both |

The tests decode every kind of film in the table but WMV3 and SVQ3. No free encoder makes those two.

WAV and FLAC never go through FFmpeg.

## How it runs

The image sets `HAGEL_FFMPEG=/ffmpeg`. Outside it, set `HAGEL_FFMPEG` to the full path of a static FFmpeg built this way. Hagel starts it as a child process for each piece of work, with ceilings on memory and time and no way to open files or the network. The `start` line says whether the kernel's Landlock helps with that.

## Sharing it

The build uses FFmpeg 9.1 under LGPL 2.1 or later, with no GPL or non-free parts. `/licenses/ffmpeg` in the image has the licence, the configure command, the address of the source and its checksum.
If you build or share it, you answer for the licence and for any patents on the codecs where you are. Give the source and the build instructions with the binary. Read [FFmpeg's guidance](https://ffmpeg.org/legal.html).

FFmpeg is linked in, so nothing updates it for you. Follow its [security fixes](https://ffmpeg.org/security.html). When one comes, change the address and the checksum in `Containerfile.ffmpeg` and build again.
