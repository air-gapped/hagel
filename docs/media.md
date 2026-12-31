# Let it fetch media by address

EmbeddingGemma 2 can fetch pictures, sound and films by itself, so that they need not be in the call. This is off until you say where it may fetch from.

## From a web server or S3

Name the hosts it may use, and give it a file with the certificate authorities you trust. Here that is `ca.pem`; the image has none of its own.

```sh
podman run --rm -p 127.0.0.1:8080:8080 \
  -e HAGEL_MEDIA_HOSTS=store.example \
  -e SSL_CERT_FILE=/ca.pem \
  -v ./ca.pem:/ca.pem:ro,Z \
  ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1
```

A call can then hold an address where it would hold the file:

```json
{"type": "image_url", "image_url": {"url": "https://store.example/boat.jpg"}}
```

Use `video_url` for a film and `audio_url` for sound. For S3, send an address signed for GET. hagel leaves the signature out of errors and logs.

## From a folder

```sh
podman run --rm -p 127.0.0.1:8080:8080 \
  -e HAGEL_MEDIA_PATH=/media \
  -v ./media:/media:ro,Z \
  ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1
```

```json
{"type": "image_url", "image_url": {"url": "file:///media/boat.jpg"}}
```

A space in a file name is written `%20`. A link in the folder must stay inside it.

## In Kubernetes

The NetworkPolicy must let hagel out to the store and to DNS. [deploy.yaml](../embeddinggemma-2/deploy.yaml) has an example in its comments.

## Name the hosts

Put a comma between them: `store.example,other.example:8443,http://audio:9000`.

A bare name means HTTPS. With `http://` everything goes in the clear, also a signed address.

hagel follows up to three redirects, but only to hosts on the list and never from HTTPS to HTTP. A name may lead to a private address, but not to the machine itself or to a cloud's metadata service. Those must be listed by number.

## Trust the right certificates

hagel uses the file in `HAGEL_MEDIA_CA`, or else the one in `SSL_CERT_FILE`. If the list has an HTTPS host and there is no valid file, hagel does not start. The other server must speak TLS 1.3. The check cannot be turned off.

**Blood's binding to [AWS-LC](https://github.com/aws/aws-lc), which does the encryption, is early and unaudited.**

## How large and how long

| | At most |
|---|---|
| A picture or sound | 15 MB |
| A sound, with FFmpeg | 64 MiB |
| All that is fetched for one call | 64 MiB |
| Time for one call | 30 seconds |
| Time to connect, or without a byte | 3 seconds |
| Calls that fetch at once | four, and fewer than the CPUs |

Films need [an image with FFmpeg](ffmpeg.md). They have no size limit of their own, since hagel reads only the parts it needs. By web address a film must be MP4 or MOV with H.264 or H.265 and an index, and the server must send pieces of a file and a strong ETag. Without that, 20 MiB is the most.

## When it goes wrong

| Status | Why |
|---|---|
| 400 | the address or the size is wrong |
| 502 | the other server failed, or the file changed |
| 503 | there is no room to fetch more now |
| 504 | it took too long |
