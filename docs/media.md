# Media by address, and films

For [EmbeddingGemma 2](../embeddinggemma-2/README.md#pictures-sound-and-video), the media build. Its page has the parts to send.

## Addresses

Off until the owner opens them. Then an `image_url`, `audio_url` or `video_url` can hold an address in place of `data:…`.

| Setting | Opens |
|---|---|
| `HAGEL_MEDIA_HOSTS=store.example,other.example:8443,http://audio:9000` | these hosts and no others. A bare name means HTTPS on port 443. With `http://` the traffic is in the clear, and so is a signed address |
| `HAGEL_MEDIA_PATH=/media` | `file:///media/a%20boat.jpg` and all other ordinary files below that folder. A link must stay inside it |

**Certificates.** Hagel trusts the PEM file in `HAGEL_MEDIA_CA`, else the one in `SSL_CERT_FILE`, else the system's. The image has none of its own, so mount one. If the list has an HTTPS host and there is no valid file, hagel does not start. It needs TLS 1.3, and there is no switch to turn the check off. [AWS-LC](https://github.com/aws/aws-lc) does the encryption. **Blood's binding to it is unaudited.**

**Hosts.** Hagel follows up to three redirects and checks each against the list. It refuses one from HTTPS to HTTP, and addresses with a user name. A listed name may lead to a private address, but not to the machine itself, a link-local address or a cloud's metadata service. Those must be listed by number.

**Signed addresses.** Sign them for GET. Hagel sends the query as it is and leaves it out of errors and logs.

**In Kubernetes** the NetworkPolicy must let hagel out to the store and to DNS. [deploy.yaml](../embeddinggemma-2/deploy.yaml) has an example in its comments.

| Limit | |
|---|---|
| A picture or sound | 15 MB. With `HAGEL_FFMPEG` a sound may be 64 MiB |
| All that is read for one call | 64 MiB. What FFmpeg reads of a `file://` film does not count |
| A server that cannot send pieces of a file | 20 MiB for the whole file |
| Time for one call | 30 seconds, and 3 to connect or without a byte. A DNS lookup cannot be cut short |
| Calls that fetch at once | four, and always fewer than the CPUs when there are two or more |

A server that sends pieces must give a strong ETag.

| Status | What went wrong |
|---|---|
| 400 | the address or the size |
| 502 | the other server failed, or the file changed |
| 503 | hagel has no room to fetch more now |
| 504 | it took too long |

## Films

Whole films need [FFmpeg](ffmpeg.md). Give the server 2700 MiB.

    curl http://127.0.0.1:8080/v1/embeddings --json @- <<END
    {"input": [{"role": "user", "content": [
      {"type": "video_url", "video_url": {"url": "data:video/mp4;base64,$(base64 -w0 embeddinggemma-2/tests/video/short.mp4)"}}]}]}
    END

Hagel takes one picture a second, at most 32, as Google's own code does. The sound is ignored, and so is a cover picture. In a film of two hours the pictures lie almost four minutes apart, so cut it into parts if a short scene must be found.

| Sent | Kinds | Size |
|---|---|---|
| in the call | all that [your FFmpeg reads](ffmpeg.md#what-each-build-reads) | just under 15 MB |
| by `file://` | the same | no limit of its own |
| by `https://` or `http://` | MP4 or MOV with H.264 or H.265 and an index | no limit of its own. Hagel reads the index, up to 32 MiB, and the parts it needs |

| Limit | |
|---|---|
| One film | two hours, 432,000 frames, 4096×2304 pixels, lying or upright |
| Frames to decode to reach the pictures | 20 billion pixels for all films in a call |
| FFmpeg | one at a time, with 400 MB, 30 seconds and 15 seconds of processor time each time it runs |
| All the work on the films of one call | 90 seconds, then 504 |
| Calls with films at once | two, or one with one or two CPUs. Others get 503 with `Retry-After` |

A large film without an index, such as a long MKV, can take more than FFmpeg's time just to list, and then gets 504.
