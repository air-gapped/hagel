# Make the Lupe GGUF

Get `model.safetensors` and `tokenizer.json` from
[`syntriq/lupe-multilingual-reranker-small` on Hugging Face](https://huggingface.co/syntriq/lupe-multilingual-reranker-small/tree/b61c95d623db5627c7839911f91b2c9542871de7) at revision
`b61c95d623db5627c7839911f91b2c9542871de7` and put them in `models/lupe/`.
From the hagel root, with Blood 0.0.28:

```sh
(cd lupe-multilingual-reranker-small/converter && blood build --release -o /tmp/lupe-converter)
/tmp/lupe-converter models/lupe models/lupe-multilingual-reranker-small-Q8_0.gguf
```

The converter checks both input SHA-256 sums before writing the GGUF.
