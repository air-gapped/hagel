# Check where an image or a program came from

GitHub signs each published image and the tar file of each program on a release page: which repository, commit and workflow made it. You can check the signature in a closed network too. You need [gh](https://cli.github.com), and for an image [skopeo](https://github.com/containers/skopeo).

## With the internet

1. Fetch what you want to carry in. For a program, download its file from the release page. For an image, get its manifest, with the version from the release page:

   ```sh
   skopeo inspect --raw docker://ghcr.io/air-gapped/hagel/tinyasr:VERSION >manifest.json
   ```

2. Get its signature. `gh` must be logged in. FILE is the tar file or `manifest.json`:

   ```sh
   gh attestation download FILE --repo air-gapped/hagel
   ```

   It names the file it wrote: `sha256:`, the checksum and `.jsonl`.

3. Get the keys to check with:

   ```sh
   gh attestation trusted-root >trusted_root.jsonl
   ```

Carry in all three files, and the image if you want one.

## In the closed network

Check the signature. It is right if the command ends with 0:

```sh
gh attestation verify FILE --repo air-gapped/hagel \
  --signer-workflow air-gapped/hagel/.github/workflows/images.yml --source-ref refs/heads/main \
  --bundle sha256:CHECKSUM.jsonl --custom-trusted-root trusted_root.jsonl
```

For an image, also look that your registry has that very image. Both lines must show the same sum:

```sh
sha256sum manifest.json
skopeo inspect --raw docker://YOUR-REGISTRY/tinyasr:VERSION | sha256sum
```

Copy the image with `skopeo copy --preserve-digests`. Other ways can pack it anew, and then the sums differ.
