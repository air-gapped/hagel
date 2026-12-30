# Many models, shared code

hagel is one program per model. The program opens the model built into its executable and gives the shared server its
facts and its work. EmbeddingGemma 2 serves `POST /v1/embeddings` with text alone or with pictures, sound and video
frames, depending on the files in the executable.

`shared/` holds the HTTP server, the GGUF reader, the sums, the CPU check and the WAV and FLAC reader. The server
binds and stops, answers `/health`, `/metrics` and `/v1/models`, and writes the start and request lines. It counts
bytes held by connections, bodies and answers, gives short calls extra queue places and room, and leaves them a worker
when it can. It gives up on expired calls and slow readers and lets the worker check if its caller has gone.

`embeddinggemma-2/` holds the executable footer, tokenizer, layers, request parser, media preparation, answers and
tests. The model supplies the scratch widths from its matrices. The shared sums use row widths in steps of 16. The
GGUF reader accepts F32, Q8_0 and BF16 tensors and names an unsupported kind when opening the file.

## What another program writes

- `main` locates and opens the built-in model, lends the server its mappings and their byte range, and calls `hagel.serve`.
- `About` supplies the model and file facts, ordered counters, POST paths, ceilings, queue waits and time to stop.
- `Classify.kind` supplies Short, Long or Media. The queue first asks whether a call is short, then checks for media once a long call has a place.
- `Work.answer(model_bytes, path, request, call)` uses the opened model to parse the HTTP request, prepare its input and do the work.
- `Call.gone` is checked at useful breaks in the work. `Call.reserve` takes the program's estimate of answer bytes before it builds the answer.
- `Done` carries the HTTP reply, counts in About's order, and any extra request log fields or error.
- The model's sums and memory estimates cover its own shapes and working buffers. The server counts the body and answer separately.

A transcription program can take a 25 MB multipart body on `/v1/audio/transcriptions` and give its long calls a smaller
queue. A reranker can read a JSON question and documents on `/v1/rerank`. Both get the whole HTTP request, including
its headers. A worker finishes before the server opens its response stream. Streaming words as they are made needs
a separate service.

## Build and check

Run Blood from the workspace root. `workspace.blood` pins Blood 0.0.27 and holds the grants. Programs pass through
the capabilities needed by `hagel`, set `allow_ffi: true` on that dependency and grant `std.os.Libc` and `hagel.Sockets`
at the root. `build.sh` builds the Linux executable, checks for the CPU check from `cpu.c` and appends the chosen files
from `models/`. The scripts, deployment files and licenses are at the root.
For a program with no model, serve an empty range with no mappings.

Run `blood check`, `blood lint` and `BLOOD_JOBS=3 blood test --release` before joining. Compare the known answers at the
same tolerances. Alternate old and new for ten pairs, with a 12-token question on core 4, a 1,022-token text on cores
0 to 7, and eight questions at a time. More than 2% slower in the middle pair of any run blocks joining. If noise
exceeds 2%, use counted instructions from `blood profile --compare`.
