# What TinyASR takes from others

[MODEL](MODEL) names the three files inside the program and their licences.

## blood-stt

The engine and the converter adapt [blood-stt](https://github.com/forktheseguys/blood-stt) at `5c70afacc55d8e1ecfcc932de71646c5c40f0d4b`, under the Apache License 2.0. [NOTICE](NOTICE) credits the original port and its source.

We changed the weight reader and packing, feature extraction, Zipformer and Zapformer, numerical kernels, language and text handling, ONNX reader, voice detection and recording splitter. For Blood's runtime, see Blood's own THIRD-PARTY-NOTICES.md.

## TinyASR

The language finder adapts TinyASR's src/lid and src/kernels.rs (Apache-2.0), with the same packed matrix operations as the recognizers. The rules for pauses and context follow its file.rs. The search for keywords follows its context.rs (Apache-2.0), which follows the ContextGraph of [icefall](https://github.com/k2-fsa/icefall) (Apache-2.0). Leaving forms of a keyword as they were heard, and most of the English endings, is an idea from [transcribe.cpp](https://github.com/anomalyco/transcribe.cpp) at `e5570b1e` (MIT). No code is taken from it.

The Zapformer follows TinyASR's [train/zapformer_v10/zapformer.py](https://huggingface.co/TelegramMessenger/TinyASR/blob/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/train/zapformer_v10/zapformer.py) (Apache-2.0): Copyright 2022-2023 Xiaomi Corp. (authors: Daniel Povey, Zengwei Yao).

The recognizers' authors report training mainly on [YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (CC BY 3.0, as they state). Telegram does not make or endorse this program.

## Under the MIT licence

- **Arm Optimized Routines.** The approximations of the logarithm and of sine and cosine use polynomial coefficients from logf and sincosf. They can also be had under Apache 2.0 with the LLVM exception; we use the MIT licence.
- **Silero VAD** finds the voice in a recording.
- **Whisper.** The language finder of TinyASR is, by its authors' words, the encoder of Whisper tiny in four bits. [Whisper](https://github.com/openai/whisper) is OpenAI's.

MIT License

Copyright (c) 1999-2022, Arm Limited.
Copyright (c) 2020-present Silero Team
Copyright (c) 2022 OpenAI

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
