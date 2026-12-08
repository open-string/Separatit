#!/usr/bin/env python3
"""export_scnet_gguf.py -- write a plain SCNet (starrytong) Sechet bundle as GGUF v3
for the native C++ runtime (engine/src/scnet/).  All tensors F32, names = the
scnet_port manifest names verbatim (no prefix; the loader looks tensors up raw).
Geometry goes into scnet.* metadata keys.

Source bundle layout is scnet_port's export_weights.py output:
  <bundle>/manifest.txt   count / name nd dim... offset(floats)
  <bundle>/weights.bin    little-endian f32 blob

  python3 scripts/export_scnet_gguf.py <bundle_dir> <out.gguf> [emit] [look]

emit/look default to 32/4 (the plain 80/32/4 streaming config).  T is derived
from the bundle (feature_conversion.0.re shape = (T/2+1, T)); prefill = (T-1)*hop
is the adapter's cold-start zero roll.
"""
import struct
import sys

GGUF_MAGIC = b'GGUF'
ALIGN = 32
T_F32 = 6   # ggml tensor type
T_U32 = 4   # gguf kv value type: uint32 scalar
T_STR = 8
T_ARR = 9


def sval(b):
    return struct.pack('<Q', len(b)) + b


def u32(v):
    return (T_U32, struct.pack('<I', v))


def main():
    bundle, out = sys.argv[1], sys.argv[2]
    emit = int(sys.argv[3]) if len(sys.argv) > 3 else 32
    look = int(sys.argv[4]) if len(sys.argv) > 4 else 4
    nfft, hop = 4096, 1024

    rows = []
    with open(f'{bundle}/manifest.txt') as f:
        n = int(f.readline())
        for line in f:
            p = line.split()
            nd = int(p[1])
            rows.append((p[0], [int(x) for x in p[2:2 + nd]], int(p[2 + nd])))
    assert len(rows) == n, f'manifest count {n} != {len(rows)} rows'
    blob = open(f'{bundle}/weights.bin', 'rb').read()
    end = 0
    for _, shape, off in rows:
        cnt = 1
        for d in shape:
            cnt *= d
        end = max(end, off + cnt)
    assert len(blob) >= end * 4, f'weights.bin {len(blob)} < {end * 4} needed'

    # T from the DFT tensor: shape (T/2+1, T) in manifest (C-order) layout
    fc = {name: shape for name, shape, _ in rows if 'feature_conversion.0.re' in name}
    assert len(fc) == 1, 'feature_conversion.0.re not found'
    shape = next(iter(fc.values()))
    T = shape[1]
    assert shape[0] == T // 2 + 1, f'unexpected fc shape {shape}'
    prefill = (T - 1) * hop

    kv = {
        'general.alignment': u32(ALIGN),
        'general.architecture': (T_STR, sval(b'audiocpp')),
        'audiocpp.weight_type': (T_STR, sval(b'f32')),
        'audiocpp.model_spec.family': (T_STR, sval(b'scnet-plain-sechet')),
        'scnet.nfft': u32(nfft),
        'scnet.hop': u32(hop),
        'scnet.T': u32(T),
        'scnet.emit': u32(emit),
        'scnet.look': u32(look),
        'scnet.prefill': u32(prefill),
        'scnet.sr': u32(44100),
        'scnet.num_sources': u32(4),
        'scnet.audio_channels': u32(2),
        'scnet.masked': u32(0),
    }

    part1 = bytearray()
    part1 += GGUF_MAGIC + struct.pack('<I', 3) + struct.pack('<QQ', len(rows), len(kv))
    for k, (t, payload) in kv.items():
        part1 += struct.pack('<Q', len(k.encode())) + k.encode()
        part1 += struct.pack('<I', t) + payload

    # data section: manifest order, f32 slices at float offsets, 32 B padded
    data = bytearray()
    offsets = []
    for name, shape, off in rows:
        cnt = 1
        for d in shape:
            cnt *= d
        offsets.append(len(data))
        data += blob[off * 4:(off + cnt) * 4]
        data += b'\0' * ((-len(data)) % ALIGN)

    infos = bytearray()
    for i, (name, shape, _) in enumerate(rows):
        b = name.encode()
        infos += struct.pack('<Q', len(b)) + b
        gshape = shape[::-1]               # ggml order: fastest first
        infos += struct.pack('<I', T_F32) + struct.pack('<Q', len(gshape))
        infos += b''.join(struct.pack('<Q', s) for s in gshape)
        infos += struct.pack('<Q', offsets[i])

    out_buf = bytearray(part1)
    out_buf += b'\0' * ((-len(out_buf)) % ALIGN)
    out_buf += infos
    out_buf += b'\0' * ((-len(out_buf)) % ALIGN)   # data section 32 B aligned
    out_buf += data
    with open(out, 'wb') as f:
        f.write(out_buf)
    print(f'wrote {out}: T={T} emit={emit} look={look} prefill={prefill}, '
          f'{len(rows)} tensors, {len(data)} data bytes')


if __name__ == '__main__':
    main()
