# Build and change it

## Build a program

You need Ubuntu 24.04 or newer with git, curl, make, gcc, clang, lld and Podman. This fetches the tools and the model, runs the tests and makes the image. It pushes nothing. FFmpeg is built for the tests only, where they use it: [a check](../scripts/holds-no-ffmpeg.sh) stops an image that holds it.

```sh
scripts/ci.sh embeddinggemma-2
```

The name is that of the program's folder. [GitHub runs the same](../.github/workflows/images.yml), and on a tag that is `v` and the version in `package.blood`, such as `v0.1.0`, it pushes one image of each program: of EmbeddingGemma 2 the one with media, never the text-only one.

## Build it step by step

1. Get Blood 0.0.30 and musl, and set them up in this shell:

   ```sh
   eval "$(scripts/tools.sh)"
   ```

2. Only for EmbeddingGemma 2, make the library that does the encryption, once:

   ```sh
   scripts/awslc.sh
   ```

3. Fetch the model:

   ```sh
   scripts/models.sh embeddinggemma-2
   ```

4. Build the program. It lands in `dist/`:

   ```sh
   ./build.sh embeddinggemma-2 media
   ```

5. Make its image, from a clean commit:

   ```sh
   ./image.sh embeddinggemma-2 media localhost
   ```

Only EmbeddingGemma 2 has a `media` build. Without that word you get the text build, which is smaller and takes only text; its image gets `-text` at the end of its name. Leave the word out for the other programs.

If you have Blood and musl already, skip the first step and set `BLOOD_MUSL_SYSROOT` to the folder with musl's `include/`, `lib/` and `COPYRIGHT`.

## Start what you built

```sh
HAGEL_LISTEN_PORT=18080 dist/embeddinggemma-2-media
```

With words after it, EmbeddingGemma 2 prints their embeddings and ends:

```sh
dist/embeddinggemma-2 "a red boat" "a blue car"
```

## Test it

Run these from the root, with the models of all three programs in place.

```sh
blood check && blood lint --dead
```

```sh
BLOOD_JOBS=3 blood test --release
```

More than three jobs can make the tests of slow callers run out of time.

Some tests need an FFmpeg and films that are not in git. A test without its file fails and says which. The first command makes the FFmpeg with Podman, the second makes the films with an FFmpeg of your own.

```sh
scripts/ffmpeg.sh
```

```sh
scripts/films.sh make dist/films
```

## Before you commit

Install [gitleaks](https://github.com/gitleaks/gitleaks), and write a file with the names that must never get out, one on each line. Keep that file outside the repository. Then install the hooks:

```sh
sh scripts/hooks.sh install ~/names.txt
```

They look for secrets and for those names, build every program and run the quick tests that your change can touch. `main` moves only to a commit that has passed. After a rebase, let them look again:

```sh
sh scripts/hooks.sh check
```

## Add a program

[Add a program](many-models.md) goes through it step by step.
