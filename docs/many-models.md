# Many models, shared code

hagel is one program per model. Each program is a single file with its model inside. The second program should need only
what is special about its model. Everything else it takes from shared code. The executable fixes the model at build time.

## The folders now

`workspace.blood` names the members, pins Blood 0.0.27 and holds the grants, each with its source. Run Blood from
the workspace root. Tests open paths from there. Build the program with `blood build embeddinggemma_2.main --release`.
The program passes on the capabilities its library's `http` needs. It sets `allow_ffi: true` for `hagel`, and
`build.sh` checks the executable for the CPU check from `cpu.c`.

`shared/` is the `hagel` library. It has the GGUF reader, the sums, the JSON log line, the form of a refusal,
the mappings lent to workers and the CPU check. It also reads WAV and FLAC into mono samples at 16 kHz, the first
piece a speech-to-text program will need. The caller supplies the duration limit and the existing FLAC buffer reserve.

`embeddinggemma-2/` holds the program and its tests and fixtures. It reads the footer for its text and media models,
knows the layers and tokenizer, and serves `/v1/embeddings`. `hearing.blood`, `vision.blood` and the spectrum in
`sound.blood` work in the model's sizes. `pictures.blood` ties picture checks to its patch and frame budgets.
`parts.blood` reads the ordered parts of an embedding request. `limits.blood` stays whole here for now, since
it uses the model's memory estimates and classifies embedding calls. The routes, metrics, and start and request
log fields stay here until step 2. When in doubt, keep code with its model until a second program needs it.

Text only and all media use the same program with different model files inside. The scripts, deployment files, licenses
and local `models/` stay at the root.

## Step 2

The program gives the shared server two things.

1. **About** gives the model name, origin, files, sums and license, its call paths, named counters and limits,
   including how long the server has to finish when asked to stop.
   The server makes the routes and serves `/health`, `/metrics` and `/v1/models`. It keeps the existing metric
   names, such as `hagel_tokens_total` and `hagel_texts_total`.
2. **Work** is a shareable Blood service implemented by a layer that holds the opened model.
   `answer(model bytes, path, request) -> Done` runs on a worker with its own mapping and a way to check whether the
   caller has gone. The program parses the request, prepares text or media, and returns the HTTP answer, counts
   in About's order, log fields such as dimensions, and any error. Shared code checks the model name, words
   refusals and measures time.

From `limits.blood`, the shared server takes the socket and connection limits, memory accounting for uploads,
queued bodies and answers, the queue, expiry, cancellation and slow upload and reader handling. It keeps extra
queue places and memory for short calls, and leaves a worker for them when long or media calls are running and
another worker is available. The program supplies the bounds, classifies calls as short, long or media, and
estimates work and answer memory. EmbeddingGemma 2 knows its decoded media sizes, token and part budgets and
the extra wait time for media. Speech to text can use a smaller queue for multipart sound uploads up to 25 MB.
Rerank can take a JSON question and documents. Each supplies its own counts. Add a separate service when a model
needs to stream words during work, since a Blood worker must finish before the server opens its stream.

The program supplies the scratch widths for its text, picture and sound layers. The shared sums still use row widths
in steps of 16. They handle Q8_0 and F32 matrices and assume BF16 for the rest. In step 2, take the sizes from
the model and reject unsupported formats when opening it.

## Steps and checks

1. Done. Split the folders and workspace.
2. Share the server through About and Work and take the sizes of the sums from the model.
3. Test the split with a tiny program with no model. It takes a 25 MB body of a different type and answers after a few seconds.
4. Give each program its build, image, deployment manifest and model page. Name its image on the manifest's `image:` line.

After each step, run all tests and check the known answers at the same tolerances. Compare speed with this program
just before the split. Alternate old and new for ten pairs, with a 12-token question on core 4, a 1,022-token text
on cores 0 to 7, and eight questions at a time. More than 2% slower in the middle pair of any run blocks joining.
If noise is greater than 2%, use counted instructions from `blood profile --compare`.
