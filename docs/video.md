# Video in EmbeddingGemma 2

**V** refers to `embedding_gemma2/video_processing_embedding_gemma2.py` in the Transformers source,
**P** is `embedding_gemma2/processing_embedding_gemma2.py`, **M** is `embedding_gemma2/modeling_embedding_gemma2.py`,
**I** is `gemma4/image_processing_gemma4.py`, and **G** is `gemma4/modeling_gemma4.py`. JSON and Jinja names refer to this checkpoint.

## Which frames

- The settings turn sampling on, target 1 fps, and cap at 32 with `uniform` overflow. With source FPS and duration,
  take `max(1, floor(duration * target_fps))` frames at indices `min(total-1, floor(i * source_fps / target_fps))`
  starting at `i=0`. This uses a constant source rate and can repeat a frame. (`processor_config.json:50–76`, V:321–354)
- If there are more than 32 candidates, select `np.linspace(0, n-1, 32, dtype=int)` positions in that list, including both ends.
  From 40 already-decoded frames this drops 4, 9, 14, 19, 24, 29, 34 and 38 (zero-based). A shorter list keeps its length.
  With the optional `truncate` strategy it would keep the first 32. (V:356–376)

## One frame through the picture code

- `fit` line 16 uses the same square-root area scale as the Google image and video processors. Video budgets
  `140 * 3² = 1,260` 16×16 patches per frame. A still picture budgets `280 * 3² = 2,520`. (V:103–109,268, I:46–52,219–220, `processor_config.json:42–46,68–74`)
- `fit` line 17 floors each scaled side to units of 48 pixels. Google returns pixels, so multiply hagel's units by 48.
  The rule can enlarge tiny frames. A square becomes 528×528 and yields 121 tokens. (V:103–112, I:46–55)
- `fit` lines 18–19 set a zero side to one unit and the far side to its original integer aspect ratio capped at
  the token budget. Google also checks for two zero sides and excess area. At video limits, 8×1280 becomes 48×6720. (V:114–141, I:57–84)
- `look_at` lines 71–76 orient a decoded picture via EXIF, fit it, then use Pillow-style separable bicubic only if its size changes.
  Google's video step takes decoded RGB frames of one size and uses torchvision bicubic with antialiasing. Its image processor uses
  that same resize and flags. Reuse the geometry with the lower limit and check pixel rounding against the fixtures. (V:178–185,214–239,275–289, I:175–191, `gemma4/video_processing_gemma4.py:187–212`)
- `look_at` lines 77–90 scale each RGB byte by `1/127.5` and subtract 1, project the patch, and add separate x and y embeddings.
  Google rescales by `1/255` in the processor and doubles around 0.5 in the model. Its patch vector is y,x,channel.
  Hagel indexes channel,y,x for its GGUF weights. Both walk patches in row order. (V:144–156,285–304, G:572–614)
- `look_at` lines 91–123 run the same 16 vision layers on one grid, with 2-D rotary positions and full attention within that grid.
  Google pads each grid to the patch budget and masks padding. Hagel works on real patches. (G:888–1044,2080–2087, `config.json:157–173`)
- `look_at` lines 124–134 average each 3×3 patch square, scale by √768, RMS-normalize and project to 512 numbers.
  Google uses the same spatial groups, drops padding and applies the same projection path. Real tokens per frame
  are `(width/48) * (height/48)` at the resized size, at most 140. (V:285–292, G:617–681,2089–2105, M:564–590,916–932)

## What goes into the text layers

- `chat_template.jinja:1` emits system text first, then content in caller order, without role words or automatic spaces.
  It emits one `<|video|>` per video part, unless the message already supplies a media placeholder in its text.
  The processor can also supply the placeholder when called with video alone. (P:196–220)
- Each frame gets its own begin-image mark 255999, its actual count of video placeholders 258884, then end-image mark
  258882. The blocks touch. `add_timestamps=false` gives no clock text between them. The tokenizer wraps the whole row
  in 2 and 1. (P:127–136,254–295, `processor_config.json:51`, `config.json:47–51,57–60,132`, `embedding_gemma2/convert_embedding_gemma2_weights.py:872–881`)
- Three square frames, with the caller's `a red boat` before and `at sea` after. Each exponent means consecutive
  copies of that ID. For video alone, omit the five word IDs. (P:265–273, V:285–292, `tests/hagel_tests.blood:215–226`)

  ```text
  2 236746 2604 9909
  255999 258884^121 258882
  255999 258884^121 258882
  255999 258884^121 258882
  502 5442 1
  ```

- The vision tower treats frames as batch items, each with its own 2-D grid. The model puts their projected
  rows into the video slots and then mixes frames and words in the bidirectional text layers,
  through sliding attention and periodic full attention. (V:294–311, G:919–953,1013–1044, M:528–556,804–824,848–854,887–933)
- With only frames, send a decoded RGB array of shape `[frames, height, width, 3]` in `videos`, in order.
  Hagel's `Part.Video` carries the ordered image files. No spacing is required. If the Google sampler has no source
  FPS or duration, it skips the rate step and still applies the frame cap. For rate sampling, supply `VideoMetadata`
  with total frame count, source FPS and duration. With timestamps off, the model gets frame order via text positions
  and gets no elapsed time. The frame counts just split the batch back into videos. (V:321–376, P:265–295, M:528–540,887–933)

- Run `python3 video-google.py` with the checkpoint at `/g/model`. In `/g/out`, `CASE.frames.json` maps original JPEG indices to resized sizes and real token counts.

## What hagel's picture code lacks

- Select up to 32 ordered frame files with integer indices `i * (n - 1) / 31` on overflow. Refuse an empty video.
  Reuse picture header checks on the selected files and require one common oriented size per video for Google parity.
  Keep the still-picture count separate. **~25 lines.** (`pictures.blood:17–49`, `serve.blood:135–166`, V:275–292,347–376)
- Give the size calculation, the header token count and `look_at` the same per-frame budget of 140.
  Reuse the existing vision layers, one frame at a time, and check the resize against the tall/wide/tiny fixtures.
  **~12 lines.** (`vision.blood:5–19,69–90`, `pictures.blood:46–49`, V:268–304)
- Emit one block per retained frame with ID 258884 in its slots. Keep word order, record each frame's first slot,
  and count each pair of boundary marks toward the token budget. A full video can use 4,546 IDs including BOS/EOS.
  **~18 lines.** (`serve.blood:57–65,135–167`, P:254–273, `config.json:132`)
- Check cancellation before decoding and during each frame's layers, replace the matching 512-wide rows, and free each
  frame as it finishes. Send the whole row once through `embed_rows`. Account for all retained frames in admission and usage.
  **~20 lines.** (`pictures.blood:51–64`, `vision.blood:99–100`, `serve.blood:128–132,218–228`, `limits.blood:5–15,38–39`)
