# How the hail GIF is made

![Hailstones fall and pile up into the word hagel, until one big stone breaks it](hagel.gif)

`hagel.gif` and its source are our own work, made on 2026-12-31, under the [MIT licence](../../LICENSE) of hagel.

`hail_shower.blood` is a film for [Bloodshot](https://github.com/anomalyco/bloodshot), written in Blood. It needs no font, picture or other file. hagel itself does not build it.

You need three things:

- Bloodshot at commit `0a23e6dfe1e2a449cc3264d5d23585790dae9ab8` (2026-12-28). It promises no compatibility before 1.0, so use that one.
- Blood 0.0.23, which `./scripts/bloodshot setup` installs.
- FFmpeg 9.1.

## Make it again

Run these in Bloodshot's folder, after setup. First put the source where Bloodshot looks for it:

```sh
cp /path/to/hagel/docs/hail/hail_shower.blood src/examples/flagship/
```

Build the film. This must say `CLEAN`:

```sh
./scripts/bloodshot verify hail_shower
```

Draw its pictures:

```sh
./target/hail_shower --stills target/hail \
  --at "$(seq -s, -f 'f%.0f' 0 184)"
```

Join them to a GIF:

```sh
ffmpeg -framerate 25 -i target/hail/f%d.png \
  -vf "split[a][b];\
[a]palettegen=max_colors=32:reserve_transparent=0:stats_mode=full[p];\
[b][p]paletteuse=dither=none:diff_mode=rectangle" \
  hagel.gif
```

The result is 1200 x 400, 7.4 seconds, 25 pictures a second, 2.7 MB, and repeats for ever.

Bloodshot can write the GIF by itself (`./scripts/bloodshot render hail_shower hagel.gif`), but with 256 dithered colours it becomes 5.7 MB.

## What the source does not say

- The picture is 600 x 200 points, drawn at two pixels a point.
- Bloodshot silently drops what goes over 4096 triangles in a frame. A stone takes seven; that is why the letters hold at most 480.
- The bodies always come in the same order: the letters' stones, the big stone, its chips.
- A stone's way in is worked out backwards from where and when it lands: rest, a small bounce, a bounce, the fall.
- The camera's shutter is closed. A moving stone is drawn out along its way instead.
- Every frame draws three turns of the loop at once, because one word's last stones fall out while the next word's first ones come in. That is what closes the loop.

Tests: `./scripts/bloodshot test --only src/examples/flagship/hail_shower.blood`. After a change, look at the pictures around the blow (125) and around the seam (184 to 0).
