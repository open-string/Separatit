"""Compare identical workloads in the old and candidate Windows x64 builds."""
import array
import json
import math
import os
import subprocess
from pathlib import Path


def run(build):
    pcm = Path(f"synthesis-{build}.f32")
    cmd = [str(Path(f"synthesis-{build}.exe").resolve()), str(pcm)]
    timing = json.loads(subprocess.check_output(cmd, text=True))
    audio = array.array("f")
    with pcm.open("rb") as stream:
        audio.frombytes(stream.read())
    return timing, audio


old, reference = run("old")
new, candidate = run("new")
if not reference or len(reference) != len(candidate):
    raise RuntimeError("Synthesis sample count changed")
signal = sum(x*x for x in reference)
error = sum((a-b)**2 for a, b in zip(reference, candidate))
if not math.isfinite(signal + error) or signal == 0 or error > signal * 1e-9:
    raise RuntimeError("Synthesis failed the 90 dB waveform agreement check")
result = {
    "audioMsPerStep": 160,
    "channels": 8,
    "samplesCompared": len(reference),
    "before": old,
    "after": new,
    "waveformSnrDb": round(10 * math.log10(signal / error), 2) if error else "identical",
    "p95Speedup": round(old["p95Ms"] / new["p95Ms"], 2),
}
report = json.dumps(result, indent=2)
print(report)
with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
    summary.write(f"### Windows x64 S′ synthesis\n\n```json\n{report}\n```\n")
