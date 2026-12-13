# Model provenance and licensing

Separatit's application code is MIT-licensed. The weight files below are tracked separately. The available public code licenses, checkpoint downloads, repository history, and model metadata do not establish commercial use, redistribution, or sublicensing rights for these exact GGUF files. The files' presence in Git LFS or an installer records distribution history. It does not establish the right to distribute them.

| GGUF file and SHA-256 | Provenance and conversion | Distribution |
| --- | --- | --- |
| `sprime_k13000ema_f16.gguf` · `eb089555eaabe18a7b735d37e82073f77a2a22efcb5a226cb9695a8235a9528e` | Sonicanvas S′ streaming student derived from the SubRoFormer research line. The import notes identify a 29M-parameter student and the `export_sprime_gguf.py` FP16 export. Initial import `e121153`. Exact training inputs, teacher checkpoint digest and weight license are unverified. | The website's original 0.2.0 build 16 DMG and Windows beta `d8c54a8` ZIP. |
| `sprime_v2_f16.gguf` · `ab8ad67d615a227551bb202962c43492ee6d13bfdc5bd74a96668c53a79e4638` | Sonicanvas S′ paper-recipe fine-tune. Commit `4c7eb67` records the segment-2 EMA endpoint, supervised L1 and multi-resolution STFT training with augmentation, and FP16 GGUF comparison against the PyTorch engine. Exact training inputs and weight license are unverified. | macOS and Windows build scripts in this checkout. |
| `scnet_plain_t80_f32.gguf` · `bd43949784a40b85528b15a8027ece4167ddeab98012169b4cb8f97b56fd55a1` | Plain SCNet streaming port. Commit `f6043b5` records the conversion from the `scnet_port` tensor manifest, using [the GGUF exporter](../scripts/export_scnet_gguf.py). Upstream SCNet describes a MUSDB-trained checkpoint published outside its source tree. The original checkpoint digest, match to that upstream artifact, and weight license are unverified. | Windows build script in this checkout. |

[Sonicanvas repository](https://github.com/open-string/sonicanvas) · [SubRoformer source](https://github.com/ArchiMickey/SubRoformer) · [SubRoformer checkpoint publication](https://huggingface.co/archimickey/SubRoformer) · [SCNet source and checkpoint link](https://github.com/starrytong/SCNet)

## Training data and permissions

Upstream SubRoformer documents MUSDB18-HQ and additional internal tracks for its Base model. This does not identify the exact data used for the S′ student or v2 fine-tune. SCNet documents MUSDB for its upstream checkpoint. The dataset publisher describes academic-use restrictions and lists track-level licenses, including noncommercial terms. Review those terms for the exact training and evaluation data, including any teacher-generated targets, separately from the license on the weights. The available records do not determine whether a particular dataset restriction applies to distributing derived weights.

The upstream SubRoformer checkpoints at [archimickey/SubRoformer](https://huggingface.co/archimickey/SubRoformer) are released by the SubRoformer authors under the [MIT License](https://github.com/ArchiMickey/SubRoformer/blob/main/LICENSE), covering commercial use, modification and conversion, redistribution (including in installers and Git LFS), and sublicensing of the upstream weights, subject to separate review of the MUSDB18-HQ dataset terms noted above. This records the upstream SubRoformer weight license; the exact training inputs, teacher checkpoint digest, and weight licenses for the derived Sonicanvas `sprime` GGUF files in the table above remain unverified here.

[SubRoformer checkpoint provenance](https://github.com/ArchiMickey/SubRoformer/blob/main/docs/checkpoints.md) · [MUSDB18 and MUSDB18-HQ terms](https://sigsep.github.io/datasets/musdb.html)

For each file, retain the checkpoint identity and hash, the training or conversion record, and the applicable license or written permission from the relevant rights holder. Record whether the permission covers commercial use, modification or conversion, redistribution in installers and Git LFS, and any sublicensing claimed for recipients.
