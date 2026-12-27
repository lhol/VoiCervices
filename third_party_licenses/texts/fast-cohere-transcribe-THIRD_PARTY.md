# Third-party components

No model weights, runtime binaries, inference transcripts, third-party source trees, or datasets are included.

- **Cohere Transcribe 2.0**: [official checkpoint and model card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0/tree/48365bd792a8542f8a833ee468c261106a9dc80d); the model card identifies its license as Apache-2.0. The model is downloaded separately.
- The v2 **Transformers** implementation is by Cohere and the HuggingFace Inc. team, copyright 2026. The attention adapter in `tools/rows.py` adapts this [Apache-2.0 code](https://github.com/huggingface/transformers/blob/99072df78023800debf516bf7f37b92ba39ebfeb/src/transformers/models/cohere_asr_v2/modeling_cohere_asr_v2.py); see headers and [the license text](third_party/Apache-2.0.txt). The remaining runtime is installed separately.
- **PyTorch** and its oneDNN backend, **NumPy**, **safetensors**, **FFmpeg**, and **util-linux** are external dependencies. Their own licenses apply; none are bundled.
- The optional native profile downloads [transcribe.cpp 0.6.0](https://github.com/handy-computer/transcribe.cpp/releases/tag/v0.6.0) and [its separate GGUF conversion](https://huggingface.co/handy-computer/cohere-transcribe-2.0-gguf/tree/c5ee570b152bafdede71a08da15a10526d889209). Upstream identifies the Python bindings as MIT; the runtime's and bundled dependencies' notices remain with the upstream release. Original model terms still apply.
- Evaluation sources: [LibriSpeech clean validation subset](https://huggingface.co/datasets/hf-internal-testing/librispeech_asr_dummy) and [FLEURS Polish](https://huggingface.co/datasets/google/fleurs). Only aggregate measurements are reported.

These notices apply to their respective components. They are not a license declaration for the rest of this repository.
