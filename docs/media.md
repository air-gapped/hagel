# Media by address

For a picture, film or sound, put one of these parts in the call's `content` array.

```json
[
  {"type":"image_url","image_url":{"url":"https://store.example/a.jpg"}},
  {"type":"video_url","video_url":{"url":"https://store.example/movie.mp4"}},
  {"type":"audio_url","audio_url":{"url":"http://audio:9000/bird.flac"}}
]
```

Sign URLs for GET. Leave the query intact. Hagel omits it from errors and logs.
Local access such as `file:///media/bird.flac` is off by default. Only files under
the directory set by `HAGEL_MEDIA_PATH` are eligible. No internet access is required.

## Owner settings

Network access is off until you set `HAGEL_MEDIA_HOSTS`, for example
`store.example,other.example:8443,http://audio:9000`. Entries are exact.
A bare name allows HTTPS on port 443. Include other ports. An `http://`
entry allows cleartext HTTP only. Anyone on that path can read a signed URL.

[AWS-LC](https://github.com/aws/aws-lc) does the encryption and checks the
certificates. **Blood's binding to it is unaudited.** TLS 1.3 is required.
Hagel uses `HAGEL_MEDIA_CA`, then `SSL_CERT_FILE` if unset, then the system
roots. A mounted PEM bundle **replaces** the system roots. HTTPS startup fails if the selected trust store is empty or invalid. There is no
switch to disable verification.

Hagel refuses user names, unlisted hosts and redirects from HTTPS to HTTP.
It checks each of up to three redirects. Names may resolve to private hosts,
but loopback, link-local, unspecified and the metadata addresses `fd00:ec2::254`
and `100.100.100.200` require an explicit numeric entry. Redirect errors show
only the original host and path.

For range requests the server must return a strong ETag and a consistent range and size.
If it ignores the first range, the whole file must fit in 20 MiB. The budget
per call is 64 MiB and 30 seconds. Connections and idle reads get three seconds.
System DNS lookups cannot be interrupted. Keep the resolver timeout short.
A fetch holds one place until its last file closes. Up to four calls can fetch
at once, leaving a worker for text. With just one worker, text can wait for
the 30-second fetch deadline or longer if DNS stalls.
A bad address or size gets 400, an upstream
failure or changed file 502, a timeout 504, and a busy server 503.
