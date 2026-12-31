# Add a program

1. Make a folder named for the program, with a `package.blood` of its own, and add the folder to `workspace.blood`.
   Take [Lupe's](../lupe-multilingual-reranker-small/package.blood) as the pattern. Blood keeps `cpu.c` only with `allow_ffi: true`.
   To fetch media, do as [EmbeddingGemma 2](../embeddinggemma-2/build.sh) does.

2. Write the model reader and the work it does. The shared GGUF reader takes F32, Q8_0 and BF16.
   It names an unsupported kind when opening the file, and `Model.require_tensors` a tensor that is missing. The shared sums need an output width that is a multiple of 16,
   and 8-bit rows whose length is a multiple of 32. They drop the rest without a word.
   Work out memory and scratch sizes from the model's own shapes. The server counts the body and answer separately.

3. Write `main` after [Lupe's](../lupe-multilingual-reranker-small/main.blood), the smallest of the three. It opens the built-in model and hands it to the shared server.
   A program with no model passes an empty range with no mappings.
   All that a program tells the server about itself is in `ProgramConfig` in [server.blood](../shared/server.blood). Lupe fills it in [limits.blood](../lupe-multilingual-reranker-small/limits.blood), and says there which calls are short.
   Give the most memory the program takes at rest, for a short call and for a long one. Then it works on no more calls at once than the container's memory limit has room for.
   The start line in the log shows the program's settings, so none of them may hold a secret.

4. Answer the calls with a `CallHandler`, also in [server.blood](../shared/server.blood). [Lupe's](../lupe-multilingual-reranker-small/serve.blood) is the pattern.
   At useful breaks, ask if the work should stop. Set aside the bytes of the answer before you make it.
   [TinyASR](../tinyasr/serve.blood) shows how to read a form, cap the workers and put short calls first. Each worker can still use the full thread pool.
   The worker finishes before the server opens the answer stream. Streaming words as they are made needs a separate service.

5. Put a `build.sh` in the program folder. The root scripts read it with `program` set to the folder name.
   Set `binary` to the default file name in `dist/`. Set `test_model` if tests need a model file to run.
   Write `build_program` to take the build mode (empty or `media`), verify the checksums, call `build_bare`
   with the output path for the bare program, and add the selected model files in the order `main` expects.
   Write `model_sources`, which gives `scripts/models.sh` a line with checksum, file and address for each file to fetch,
   and `convert_model` if they must be converted. Name the revision in `MODEL`, and add the program to the workflow's list.
   Write `answers_a_call`, which sends one real call to a started image and fails unless the answer is right.
   If it links in more than Blood and musl, write `take_program_texts` to bring those licence texts to the image.
   Keep the file names and checksums with the program. See [the EmbeddingGemma 2 build](../embeddinggemma-2/build.sh).

6. Put `deploy.yaml`, `MODEL`, `README.md` and the model's own `LICENSE` in the program folder. Put the name and tag of the media build's image
   on one plain `image:` line in the manifest. For a program with one build, use its only image name.
   If there are two builds, set `media_binary` in the program's `build.sh` to the media file name in `dist/`.
   The image of the text build then gets `-text` at the end of its name. Say which files each image holds in `MODEL`.
   List the model files, build modes and calls on the program's page.
   Link the page from the root README.
   Each program holds one model.

7. From the workspace root, run `blood check`, `blood lint --dead` and `BLOOD_JOBS=3 blood test --release`.
   Keep known answers in the program's tests and check them at the same tolerances.
   Run `./build.sh PROGRAM` and, if it takes media, `./build.sh PROGRAM media`.
   Start each build and try its calls. Check that `/v1/models` gives the expected model and `/health` answers while it works.
   A later change must not make it slower. Alternate old and new for ten pairs: a short call on one core,
   a long one on eight, and eight short ones at a time. More than 2% slower in the middle pair stops the change.
   If the machine is not quiet enough for that, compare counted instructions with `blood profile --compare`.
   From a clean commit, run `./image.sh PROGRAM` and, if there are two builds, `./image.sh PROGRAM media`.
