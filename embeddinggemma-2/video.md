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

## Sending a film

Set `HAGEL_FFMPEG` to the absolute path of a static ffmpeg at startup (`/ffmpeg` in the video image).
The ordinary image has none. With it unset, send JPEG frames instead.

    video=embeddinggemma-2/tests/video/short.mp4
    curl -fsS http://127.0.0.1:8080/v1/embeddings --json @- <<END
    {"input":[{"content":[
      {"type":"video_url","video_url":{"url":"data:video/mp4;base64,$(base64 -w0 "$video")"}}
    ]}]}
    END

- Use any `data:video/…;base64,` type except `jpeg`, which means separate frames. The bytes determine
  the format. Hagel ignores sound and uses the first video track after skipping marked covers
  and attached pictures. A cover alone cannot supply a video. Other parts can go before or after.
- Hagel reads the sample table directly for ordinary H.264 and H.265 MP4 and MOV.
  For inline and local films with an unreadable index, multiple edits or fragments, it asks
  ffmpeg to list packets by stream copy. Limit refusals are final. Over HTTP or HTTPS the
  index must be readable directly.
- Other codecs and containers such as AVI, MTS, MKV and WMV need the larger static
  ffmpeg. Hagel sorts packets by presentation
  time, drops discard packets and rejects missing or duplicate times or a missing final duration.
  Rate is packet count over the span from first display to last end. Some cameras store one
  packet per field. Each selected timestamp must yield a whole picture, even after a missed seek.
- Each film may last 7,200 seconds and hold 432,000 packets (two hours at 60 fps), whether
  sent inline, from a folder or by address. In a film of two hours the 32 pictures lie almost
  four minutes apart, so cut a long film into parts if a short scene must be found.
- The ffmpeg list has a 46 MiB ceiling. For 432,000 H.264 packets we measured 28,067,547 bytes
  in MP4 and 47,507,512 in MPEG-TS, which includes a stream ID on every packet.
  The parent reads the list in chunks and keeps only the selected times after indexing each film.
- Allow 9,437,184 pixels per frame (4096×2304 in either orientation).
  The 20,000,000-byte body and 8,192-token input limits still apply.
  Before decoding, hagel sums the pixels from each preceding key frame through its pick across all films
  and refuses more than 20 billion. A missed seek costs another full pass.
- At most two film calls can wait or decode, fewer with one or two workers. Further calls get 503 with `Retry-After`.
  A stalled network share can hold the decoder until it responds.
- One child runs at a time with 400 MB, 15 CPU seconds and 30 seconds elapsed. Waiting, listing and
  decoding share 90 seconds per call. Give a four-CPU pod 2700 MiB. Insufficient room or a busy
  decoder at the end of the wait gives 503 with `Retry-After`. The start line reports Landlock and
  cgroup v2 memory accounting. Without a readable cgroup limit only the child's own ceiling applies.
- A large film without an index can still time out with HTTP 504. On four cores, listing a
  synthetic 30 GiB MKV without cues (30,720 padded MJPEG packets at 5 fps) hit the 15 CPU
  second limit after 8.8 seconds elapsed. The child can use more than one core.

### Index memory

On four cores, a release test indexed two-hour films with 432,000 packets each and kept the
results and open files together. The table shows the increase in the parent's peak RSS over
the test baseline, before decoding and without the model. The range test used local bytes
through the HTTP range planner. It bypassed the token check so all eight films could be measured.

| Index path | One film | Eight films |
|---|---:|---:|
| Local MP4 | 5.1 MiB | 6.7 MiB |
| MP4 with range planning | 15.3 MiB | 20.7 MiB |
| MPEG-TS packet list | 13.3 MiB | 13.5 MiB |

Each film releases its full packet table before the next one. These peaks fit the 1,400 MB
working allowance in the 2,300 MiB deployment, so the packet count applies per film.
The child and memory files are accounted for separately.

## Reading pieces

With [addresses enabled](README.md#media-addresses), an indexed MP4 or MOV may be larger than
the call. Hagel reads the box headers and the index (up to 32 MiB), even at the end of the file.
Over HTTP or HTTPS it reads from the preceding key frame through 30 samples past each pick.
At a key frame it includes the previous group too. It joins gaps of up to 64 KiB. Unread regions stay empty in a sparse memory file. On a decoder error
hagel can read 90 more samples once. Reads share a 64 MiB allowance per call. The frame,
duration and work limits still apply.

For `file://`, the decoder always reads the pinned file directly, with a fresh read-only
handle for each pass. Hagel checks size and change time before and after the frames.
Listing scans the entire file. Decoder reads are outside the 64 MiB
budget. The 90-second deadline and the same packet, pixel and duration limits apply.

## Sending frames to hagel

- Send JPEGs in playback order with `data:video/jpeg;base64,`. The caller chooses the frame rate. For more than 32 frames, hagel retains indices `i * (n - 1) / 31` for `i` from 0 to 31. Every retained frame in a video must have the same oriented size.
- Each retained frame uses the 140-token vision budget. The two boundary marks count toward the request's usage and token limit. A full video can use 4,546 IDs including BOS and EOS.
- Hagel decodes and runs vision on one picture or frame at a time, copies its 512-wide rows into place, and releases it. The whole row goes through the text layers once. Hagel checks for a hangup before decoding and before each vision layer.
- The standalone cases in `embeddinggemma-2/tests/video.json` use generated JPEGs in `embeddinggemma-2/tests/video/` and reference vectors from Google's model.
