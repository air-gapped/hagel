# Make the TinyASR GGUF

Put the 38 uncompressed `.tzf` files from the [pinned TinyASR revision](../MODEL)
together in `models/tinyasr/`, with names such as `en-es-it-pt.tzf`.
From the workspace root with Blood 0.0.28, run

    mkdir -p dist
    blood build tinyasr_converter.main --release -o dist/tinyasr-converter
    dist/tinyasr-converter models/tinyasr > models/tinyasr.gguf
    sha256sum models/tinyasr.gguf

Compare the sum with [MODEL](../MODEL). The converter writes the index,
floating-point values and packed weights for each recogniser in a fixed order.
The server reads the GGUF directly. It also needs the separate voice detector
at build time.
