# What is new

What a user of the programs notices. The newest is at the top.

## 0.1.202701020015

The first release. Three programs, each one file with its model inside:

- **EmbeddingGemma 2** turns text, pictures, sound and video into embeddings, with OpenAI's API.
- **Lupe** puts documents in order for a query, with the APIs of Cohere and Jina.
- **TinyASR** turns speech into text in 75 languages, with OpenAI's API: a whole recording, sentence by sentence, or while somebody speaks.

They need an x86-64 processor with AVX2, and no GPU. Without FFmpeg, sound must be WAV or FLAC and video comes as frames; [you can add FFmpeg](https://github.com/air-gapped/hagel/blob/main/docs/ffmpeg.md).
