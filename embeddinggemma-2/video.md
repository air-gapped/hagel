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

- `fit` uses the same square-root area scale as the Google image and video processors. Video budgets
  `140 * 3² = 1,260` 16×16 patches per frame. A still picture budgets `280 * 3² = 2,520`. (V:103–109,268, I:46–52,219–220, `processor_config.json:42–46,68–74`)
- `fit` floors each scaled side to units of 48 pixels. Google returns pixels, so multiply hagel's units by 48.
  The rule can enlarge tiny frames. A square becomes 528×528 and yields 121 tokens. (V:103–112, I:46–55)
- `fit` sets a zero side to one unit and the far side to its original integer aspect ratio capped at
  the token budget. Google also checks for two zero sides and excess area. At video limits, 8×1280 becomes 48×6720. (V:114–141, I:57–84)
- `look_at` orients a decoded picture via EXIF, fits it, then uses Pillow-style separable bicubic only if its size changes.
  Google's video step takes decoded RGB frames of one size and uses torchvision bicubic with antialiasing. Its image processor uses
  that same resize and flags. Reuse the geometry with the lower limit and check pixel rounding against the fixtures. (V:178–185,214–239,275–289, I:175–191, `gemma4/video_processing_gemma4.py:187–212`)
- `look_at` scales each RGB byte by `1/127.5` and subtracts 1, projects the patch, and adds separate x and y embeddings.
  Google rescales by `1/255` in the processor and doubles around 0.5 in the model. Its patch vector is y,x,channel.
  Hagel indexes channel,y,x for its GGUF weights. Both walk patches in row order. (V:144–156,285–304, G:572–614)
- `look_at` runs the same 16 vision layers on one grid, with 2-D rotary positions and full attention within that grid.
  Google pads each grid to the patch budget and masks padding. Hagel works on real patches. (G:888–1044,2080–2087, `config.json:157–173`)
- `look_at` averages each 3×3 patch square, scales by √768, RMS-normalizes and projects to 512 numbers.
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
  copies of that ID. For video alone, omit the five word IDs. (P:265–273, V:285–292, `embeddinggemma-2/tests/hagel_tests.blood:215–226`)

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
- For a reference run with Google's processor, pass the ordered RGB array of shape `[frames, height, width, 3]` in `videos`.
  Hagel's `Part.Video` carries the ordered image files. No spacing is required. If the Google sampler has no source
  FPS or duration, it skips the rate step and still applies the frame cap. For rate sampling, supply `VideoMetadata`
  with total frame count, source FPS and duration. With timestamps off, the model gets frame order via text positions
  and gets no elapsed time. The frame counts just split the batch back into videos. (V:321–376, P:265–295, M:528–540,887–933)

## Sending a whole MP4

MP4 is off unless the media server starts with `HAGEL_FFMPEG` set to an absolute path.
Use `/ffmpeg` in the image that includes it. The ordinary image has none.
Only a static program will do. Build one with the decoder stage of `Containerfile.ffmpeg`.
The program must support seekable `fd:` input, the MOV demuxer, seeking, rotation and RGB24 rawvideo output.
Hagel checks that it starts before listening, and names the step that failed if it does not.

    video=embeddinggemma-2/tests/video/short.mp4
    curl -fsS http://127.0.0.1:8080/v1/embeddings --json @- <<END
    {"input":[{"content":[
      {"type":"video_url","video_url":{"url":"data:video/mp4;base64,$(base64 -w0 "$video")"}}
    ]}]}
    END

- Send MP4 or MOV, as `data:video/mp4` or `data:video/quicktime`. The bytes decide, not the label.
  The video must be H.264 or H.265 in one continuous edit. An initial empty edit is fine.
- Fragments are not supported. `ffmpeg -i in.mp4 -c copy out.mp4` joins them. Nor are several edits
  or a changed speed. `ffmpeg -i in.mp4 out.mp4` encodes such a film anew.
  Audio in the file is ignored. Other parts, including sound, can go before or after it.
- At most 9,437,184 pixels (the area of 4096×2304), 108,000 frames and 1,800 seconds per MP4.
  The usual 20,000,000-byte body and 8,192-token input limits apply.
- Hagel reads the index before starting ffmpeg. The rate is the frame count divided by the span
  from the first presentation time to the end of the last frame. The rule above takes one frame
  per whole second (at least one), then at most 32 of those. A ten-second 24 fps file ends its
  sample at frame 216, even though frame 239 is the last in the file.
- To read one sample, ffmpeg decodes from the previous key frame up to and including that sample.
  Hagel adds up those frame counts times picture area across every video in the call.
  Above 20 billion pixels it refuses the call before starting any decoder. Shorter gaps between
  key frames cost less. For instance, 32 seeks of up to 60 frames each at 3840×2160 fit.
- Hagel writes each video once to a sealed memory file. For each distinct sample, one restricted
  ffmpeg starts with a fresh read-only handle and seeks to the presentation time. Hagel checks
  the RGB byte count and exit status, resizes the frame and keeps the small grid for vision.
  Only one ffmpeg runs at a time across the server. Waiting and decoding share 90 seconds per call.
  Each child has 15 CPU seconds and 30 seconds elapsed. These ceilings can stop a demanding video.
- Give a four-CPU media pod 2700 MiB with MP4 enabled (2300 MiB by default). Hagel reserves 400 MB
  for decoding, once per call, and returns 503 with `Retry-After` if there is too little space
  or other calls keep ffmpeg busy for the whole 90 seconds.
- Each child has a 400 MB address space limit. It can open no file, signal no process and make only
  the system calls it needs. If memory runs out, the kernel stops it before hagel.
- The start line says how it is shut in. `ffmpeg_landlock` is false where the kernel has no Landlock.
  `ffmpeg_memory` says if a cgroup v2 limit was found. Without one hagel cannot tell how much is free,
  so only the child's own 400 MB limit holds.

## Sending frames to hagel

- Send JPEGs in playback order with `data:video/jpeg;base64,`. The caller chooses the frame rate. For more than 32 frames, hagel retains indices `i * (n - 1) / 31` for `i` from 0 to 31. Every retained frame in a video must have the same oriented size.
- Each retained frame uses the 140-token vision budget. The two boundary marks count toward the request's usage and token limit. A full video can use 4,546 IDs including BOS and EOS.
- Hagel decodes and runs vision on one picture or frame at a time, copies its 512-wide rows into place, and releases it. The whole row goes through the text layers once. Hagel checks for a hangup before decoding and before each vision layer.
- The standalone cases in `embeddinggemma-2/tests/video.json` use generated JPEGs in `embeddinggemma-2/tests/video/` and reference vectors from Google's model.
