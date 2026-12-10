#!/usr/bin/env python3
"""Repack the official SubRoFormer Original Base FP16 checkpoint for Separatit.

Requires gguf, numpy and safetensors. Tensor shapes and values are preserved,
with names placed under weights/. The metadata selects GEGLU in the stream.
"""
import argparse
import hashlib
from contextlib import closing
from pathlib import Path
from tempfile import TemporaryDirectory

from gguf import GGUFWriter
from safetensors import safe_open


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkpoint", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.checkpoint.resolve() == args.output.resolve():
        parser.error("choose an output path different from the input checkpoint")
    with args.checkpoint.open("rb") as source:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
    if digest != "1cdcafa9fd84a0a78df71b159c8896040a57d1ab5d6c783154c078952521ad0b":
        parser.error("expected the official subroformer_base_4stem_1400000_ema_fp16.safetensors")

    # Publish the GGUF only after the writer has finished and closed the file.
    with TemporaryDirectory(dir=args.output.parent) as directory:
        converted = Path(directory) / args.output.name
        with closing(GGUFWriter(converted, "subroformer")) as writer:
            writer.add_name("SubRoFormer Original Base 1.4M EMA FP16")
            writer.add_string("srf.source_sha256", digest)
            writer.add_string("srf.fusion", "geglu")
            writer.add_uint32("srf.dim", 576)
            writer.add_uint32("srf.ffn", 1536)
            writer.add_uint32("srf.n_layers", 12)
            with safe_open(args.checkpoint, framework="np") as source:
                for name in sorted(source.keys()):
                    writer.add_tensor("weights/" + name, source.get_tensor(name))
                writer.write_header_to_file()
                writer.write_kv_data_to_file()
                writer.write_tensors_to_file()
        converted.replace(args.output)


if __name__ == "__main__":
    main()
