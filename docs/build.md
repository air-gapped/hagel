# Build and change it

## Build a program

You need Ubuntu 24.04 or newer with git, curl, make, gcc, clang, lld and Podman. This fetches the tools and the model, runs the tests and makes the image. It pushes nothing. FFmpeg is built for the tests only, where they use it: [a check](../scripts/holds-no-ffmpeg.sh) stops an image that holds it.

```sh
scripts/ci.sh embeddinggemma-2
```

The name is that of the program's folder. [GitHub runs the same](../.github/workflows/images.yml) on each push to `main`.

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

## Make a release

A release has one version: `0.1`, then the date and the time in UTC as one number, such as `0.1.202701312359`. It is made once for all programs. They say it themselves in their start log and in `hagel_info`, and it is the tag of the images, the git tag after a `v`, and the title of the release page. What you build by hand says `0.1.not-released`; an image always has a version.

1. Write what a user notices under `## Next release` at the top of `CHANGELOG.md`. It becomes the text of the release page.

2. Push to `main`, and wait until the run of that commit is green.

3. Prepare. This builds all images, asks each of them something, and puts images and programs on a draft of the release page. Only those who may write to the repository see it:

   ```sh
   gh workflow run images.yml
   ```

4. Look at the draft on GitHub. If it is good, publish it with its version:

   ```sh
   gh workflow run images.yml -f publish=VERSION
   ```

5. In `CHANGELOG.md`, change `Next release` to the version, and commit.

Do not push to `main` between steps 2 and 5: only the newest commit there is released, and a draft of an older one must be prepared again.

Step 4 builds nothing. It fetches the images from the draft, looks that they are the ones that were tried, and asks each of them something again. Then each image is sent under its version, and `0.1` and `latest` are moved to it. Last, the images are taken off the page, and it is opened with the programs as tar files, with their licences and checksums. The git tag comes then.

If a step breaks, start it again as a new run, not with GitHub's "Re-run". Step 3 then makes a new version and deletes the draft that the same commit had. If step 4 breaks, `0.1` or `latest` can be new for some programs and old for others until it has been run again. If it says so, start again at step 3.

[The first step](../scripts/may-release.sh) refuses, and says why, if the commit is not the newest on `main`, its run is not green, it is not newer than the last release, or `CHANGELOG.md` says nothing new.

Of EmbeddingGemma 2 only the image with media is published, never the text-only one.

GitHub then signs where the images and the files came from. [Anybody can check that](check-origin.md), also without the internet.

If only the job `attest` failed, run it again with GitHub's "Re-run failed jobs".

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
