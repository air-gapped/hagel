# TinyASR

The engine and converter adapt [blood-stt](https://github.com/forktheseguys/blood-stt) at
`5c70afacc55d8e1ecfcc932de71646c5c40f0d4b` under the Apache License 2.0.
[NOTICE](NOTICE) credits the original port and its source. We changed the
weight reader and packing, feature extraction, Zipformer and Zapformer,
numerical kernels, language and text handling, ONNX reader, voice detection
and recording splitter. See Blood's THIRD-PARTY-NOTICES.md for its runtime.

The finder adapts TinyASR’s src/lid and src/kernels.rs (Apache-2.0), using
the same packed matrix operations as the recognisers.

The pause and context rules in the engine follow TinyASR's file.rs. The log
and trigonometric approximations use polynomial coefficients from Arm
Optimized Routines (logf and sincosf, MIT OR Apache-2.0 WITH
LLVM-exception), Copyright Arm Limited.

[MODEL](MODEL) identifies the three embedded files and their licences. The
recognisers' authors report training mainly on
[YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (CC BY 3.0).
Telegram does not make or endorse this program.

## Silero VAD

MIT License

Copyright (c) 2020-present Silero Team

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
