# Run it for real

For you who keep hagel running, in a container on one machine or in Kubernetes.

## What it needs

An x86-64 server with Linux. The processor must have AVX2, FMA, F16C, BMI1, BMI2 and LZCNT, as nearly every server since 2015 has. hagel checks this itself when it starts.

| | Image | Memory to give it |
|---|---:|---:|
| EmbeddingGemma 2 | 0.9 GB | 2300 MiB |
| Lupe | 0.2 GB | 1024 MiB |
| TinyASR | 1.8 GB | 1024 MiB |

## Run it in a container

```sh
podman run --rm --read-only --memory 2300m \
  -p 127.0.0.1:8080:8080 \
  ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1
```

`--read-only` is safe because hagel never writes to disk. `--memory` keeps it from taking more than you planned: hagel reads the limit, and works on no more long calls at once than it has room for.

It is ready when this answers `ok`:

```sh
curl http://127.0.0.1:8080/health
```

To run several programs on one machine, give each its own port: change the first `8080` in `-p`. Stop one with Ctrl+C or `podman stop`.

### Keep it running

With Docker, take `--restart unless-stopped` and `-d` instead of `--rm`. With Podman, let systemd start it, also after a reboot. Save this as `/etc/containers/systemd/hagel.container`:

```ini
[Container]
Image=ghcr.io/air-gapped/hagel/embeddinggemma-2:0.1
PublishPort=127.0.0.1:8080:8080
ReadOnly=true
PodmanArgs=--memory=2300m

[Service]
Restart=always
TimeoutStartSec=900

[Install]
WantedBy=multi-user.target
```

```sh
sudo systemctl daemon-reload
```

```sh
sudo systemctl start hagel
```

## Run it in Kubernetes

Each program has a `deploy.yaml` with a Deployment, a Service and a NetworkPolicy. It passes the strictest Pod Security level, `restricted`. Run the commands from a copy of this repository.

```sh
kubectl create namespace hagel
```

```sh
kubectl apply -n hagel -f embeddinggemma-2/deploy.yaml
```

To try it from your own computer, open a way in and make the same calls as on the program's page:

```sh
kubectl port-forward -n hagel deploy/hagel-embeddinggemma-2 8080:8080
```

The other two are called `hagel-lupe` and `hagel-tinyasr`. Other pods call `http://hagel-embeddinggemma-2.hagel:8080`.

### Decide who may call it

hagel has no login. The NetworkPolicy lets nothing out, but it lets every pod in the cluster in. If that is too open, narrow its `ingress`. This lets in the pods of hagel's own namespace, the router below among them, and KEDA. Add the namespaces of your callers, and of Prometheus if it reads the metrics:

```yaml
  ingress:
    - from:
        - podSelector: {}
        - namespaceSelector: { matchLabels: { kubernetes.io/metadata.name: keda } }
      ports:
        - { port: http }
```

### Stay on one build

The tag `0.1` moves with each build, so a restart can bring a newer one. To choose yourself, use the long tag: `0.1.` and a date and time. The `start` line in the log says which one you run. You can also [check where an image came from](check-origin.md).

### Add pods when the queue grows

With [KEDA](https://keda.sh) in the cluster, this adds and removes pods of EmbeddingGemma 2 to suit the queue:

```sh
kubectl apply -n hagel -f deploy/keda.yaml
```

### Send each call to the shortest queue

This puts the [llm-d router](https://github.com/llm-d/llm-d-router) in front of EmbeddingGemma 2. The router may read the pods in its namespace. Its release 1.1.0 lets only text through.

```sh
kubectl apply -n hagel -f deploy/llm-d.yaml
```

### Keep to the right nodes

If some nodes lack AVX2, [deploy/nodes-with-avx2.yaml](../deploy/nodes-with-avx2.yaml) keeps hagel off them. The command is in the file.

## Choose CPU and memory

More CPUs let hagel work on more calls at once, and more long calls at once need more memory. At 2300 MiB, EmbeddingGemma 2 has room for three long ones.

Give it at least two CPUs if long and short calls mix. Then one is always left for the short ones.

One large container answers about as many short calls as several small ones with as many CPUs together, so choose what suits your machines.

## Settings

Give them as environment variables, for example `-e BLOOD_THREADS=2`.

| Setting | Default |
|---|---|
| `HAGEL_LISTEN` | `127.0.0.1`; in the image `0.0.0.0` |
| `HAGEL_LISTEN_PORT` | `8080` |
| `BLOOD_THREADS` | the CPUs it may use |

There are more for [FFmpeg](ffmpeg.md), for [media by address](media.md) and for [the languages of TinyASR](../tinyasr/README.md#choose-the-language).

## When it is full

hagel says no early instead of slowing down for everybody. A 503 always has `Retry-After`.

| What happens | The caller gets |
|---|---|
| The call is too large | 413 |
| There is no room for more calls | 503, before any work |
| The call waits too long in the queue | 503 |
| No room for another talk with TinyASR | 503, before the socket opens |
| A talk has got more than 10 seconds behind | an error that says so, and the talk is closed |

How much each program holds:

| | EmbeddingGemma 2 | Lupe | TinyASR |
|---|---:|---:|---:|
| Places in the queue | 64 | 32 | 19 |
| More places for short calls | 16 | 16 | 19 |
| Longest wait, short call | 30 s | 30 s | 30 s |
| Longest wait, long call | 120 s | 120 s | 120 s |

A call is short up to 1 KB of text for EmbeddingGemma 2, up to eight short documents for Lupe, and up to five seconds of WAV or FLAC for TinyASR. A call with pictures, sound or video may wait 300 seconds in EmbeddingGemma 2.

With two threads or more, a long call is refused only when that many long calls wait, however many short ones there are. So more can wait in all than the two rows together: up to 80 in Lupe.

### Put a proxy in front of strangers

A handful of callers who send large calls slowly can fill hagel, so that others get 503. So can many tiny calls that take long: 30 seconds of silence fit in 146 bytes of FLAC. If you do not know your callers, put a proxy in front that limits each one. Let it close idle connections after less than 30 seconds, since hagel closes its own then.

## Log

hagel writes JSON lines to standard output. They never hold what was sent or answered. They can hold the names of fields hagel does not know, and the host and path of a media address that failed.

- **`start`** says which model is inside, with its checksum, and every limit and setting. `calls_at_once` and `long_calls_at_once` say how much it works on together.
- **`request`** comes once for each call. `ms` is the time from the whole call to the answer, and `wait_ms` the part spent in the queue. If the caller sent a `traceparent`, its `trace_id` is there. For a refused call, `error` gives the message sent to the caller. If a limit refused it before work began, `limit` names it as in `start`.

## Metrics

```sh
curl http://127.0.0.1:8080/metrics
```

This is Prometheus text: calls by status, how long they took and waited, and how many run and wait now. Like `/health`, it answers while the model works. The queue stands there twice, also under vLLM's names (`vllm:…`), since the llm-d router looks for those. For live speech, `hagel_talks` and `hagel_talks_max` say how many talks are open and how many fit.
