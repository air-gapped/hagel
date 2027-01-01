# Add a program

For you who want one more model in hagel. Lupe is the smallest of the three programs, so take it as the pattern. PROGRAM below is the name of your folder.

## 1. Make the folder

Give it a [package.blood](../lupe-multilingual-reranker-small/package.blood) of its own, and add the folder to `workspace.blood`. Keep `allow_ffi: true`, or Blood leaves out `cpu.c`, which checks the processor.

## 2. Read the model and do the work

The shared reader takes GGUF files with F32, Q8_0 and BF16. Ask for the tensors you need with `Model.require_tensors`, so that a missing one is named.

**The shared sums drop what does not fit, without a word.** The output width must be a multiple of 16, and the length of 8-bit rows a multiple of 32.

Work out the memory you need from the model's own shapes.

## 3. Tell the server about it

Write `main` after [Lupe's](../lupe-multilingual-reranker-small/main.blood). It opens the model and hands it to the shared server.

What the server must know stands in `ProgramConfig`, in [server.blood](../shared/server.blood). Lupe fills it in [limits.blood](../lupe-multilingual-reranker-small/limits.blood), where it also says which calls are short.

Give the most memory the program takes at rest, for a short call and for a long one. The server then works on no more calls at once than there is room for.

The log shows every setting when the program starts, so none may hold a secret.

## 4. Answer the calls

Write a `CallHandler` after [Lupe's](../lupe-multilingual-reranker-small/serve.blood).

- At useful breaks, ask if the work should stop.
- Set aside the bytes of the answer before you make it.

For more, see these two:

- [TinyASR](../tinyasr/serve.blood) reads a form, limits its workers, lets short calls go first and [sends its answer in pieces](../tinyasr/stream.blood).
- [EmbeddingGemma 2](../embeddinggemma-2/build.sh) fetches media.

## 5. Make it build

Write a `build.sh` in the folder. The scripts in the root read these from it:

| Name | What it is |
|---|---|
| `binary` | the file's name in `dist/` |
| `media_binary` | the same for a media build, if there is one |
| `test_model` | the model file the tests need, if any |
| `tests_need_ffmpeg` | `yes` if the tests use FFmpeg |
| `model_sources` | prints checksum, file and address of each model file |
| `convert_model` | converts them, if needed |
| `build_program` | checks the files, builds, and adds the model |
| `answers_a_call` | asks a started image and checks the answer |
| `take_program_texts` | brings more licence texts, if needed |

`build_program` calls `build_bare`, and adds the model files in the order `main` expects them. The [build of EmbeddingGemma 2](../embeddinggemma-2/build.sh) shows a media build, and [Lupe's](../lupe-multilingual-reranker-small/build.sh) a model that must be converted.

Then add the program to the list in [the workflow](../.github/workflows/images.yml), and to `published_programs` in [program.sh](../scripts/program.sh) if a release shall publish it.

## 6. Put the rest beside it

- `deploy.yaml`, with the image's name and tag on one plain `image:` line.
- `MODEL`, which names the model, its exact version and the files in each image.
- `LICENSE`, the model's own.
- `README.md`, like that of the other programs, with a link from the front page.

## 7. Try it

Put known answers in the program's tests, and [run all tests](build.md#test-it). Then build it:

```sh
./build.sh PROGRAM
```

Start it and make its calls. `/v1/models` must name the model, and `/health` must answer while it works. At last make the image, from a clean commit:

```sh
./image.sh PROGRAM
```

## Keep it fast

A later change must not make a program slower. Run old and new in turn, ten times each: a short call on one core, a long one on eight, and eight short ones together. If the middle pair is more than 2% slower, the change stops.

If the machine is not quiet enough for that, count clock cycles on one fast core, with `perf stat -e cycles:u` on the running server. A change for speed stays only if the cycles or the time fall.

The number of instructions, as from `blood profile --compare`, only helps you find the place. Fewer instructions can take longer: on 2027-01-01 a change did TinyASR's work with half of them and was 17 to 33% slower, since it read much more from memory.
