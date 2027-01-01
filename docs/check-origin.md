# Check where an image came from

GitHub signs each published image: which repository, commit and workflow made it. You can check the signature in a closed network too. You need [gh](https://cli.github.com) and [skopeo](https://github.com/containers/skopeo).

## With the internet

Get the image's manifest, its signature, and the keys to check with. `gh` must be logged in. Take the version from the release page.

```sh
skopeo inspect --raw docker://ghcr.io/air-gapped/hagel/tinyasr:VERSION >manifest.json
```

```sh
gh attestation download manifest.json --repo air-gapped/hagel
```

```sh
gh attestation trusted-root >trusted_root.jsonl
```

The second command names the file it wrote: `sha256:`, the image's digest and `.jsonl`. Carry it in with the other two and the image.

## In the closed network

1. Check the signature. It passes if the command ends with 0:

   ```sh
   gh attestation verify manifest.json --repo air-gapped/hagel --bundle sha256:DIGEST.jsonl --custom-trusted-root trusted_root.jsonl
   ```

2. Look that your registry has that very image. Both lines must show the same sum:

   ```sh
   sha256sum manifest.json
   skopeo inspect --raw docker://YOUR-REGISTRY/tinyasr:VERSION | sha256sum
   ```

Copy the image with `skopeo copy --preserve-digests`. Other ways can pack it anew, and then the sums differ.
