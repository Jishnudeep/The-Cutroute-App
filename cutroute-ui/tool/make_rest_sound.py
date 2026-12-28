"""Generate the short Android rest-done notification sound (res/raw/rest_done.wav).

Stdlib-only. Produces ~1.05s of three crisp rising beeps with slight harmonics
so they cut through gym background noise without clipping or clicking.
"""

from __future__ import annotations

import math
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
MAX_AMPLITUDE = 0.85 * 32767.0
FADE_MS = 10.0

# (frequency_hz, duration_s, gap_after_s)
BEEPS = (
    (987.77, 0.16, 0.08),   # B5
    (1174.66, 0.16, 0.08),  # D6
    (1567.98, 0.42, 0.04),  # G6 (longer final beep)
)


def _envelope(index: int, total: int, fade_samples: int) -> float:
    if fade_samples <= 0:
        return 1.0
    if index < fade_samples:
        return 0.5 * (1.0 - math.cos(math.pi * index / fade_samples))
    remaining = total - 1 - index
    if remaining < fade_samples:
        return 0.5 * (1.0 - math.cos(math.pi * remaining / fade_samples))
    return 1.0


def _synth_beep(freq_hz: float, duration_s: float) -> list[int]:
    total = int(round(SAMPLE_RATE * duration_s))
    fade = min(int(round(SAMPLE_RATE * FADE_MS / 1000.0)), total // 2)
    raw = []
    for i in range(total):
        t = i / SAMPLE_RATE
        # Fundamental plus gentle 2nd/3rd harmonics so small speakers carry it.
        sample = (
            math.sin(2.0 * math.pi * freq_hz * t)
            + 0.25 * math.sin(2.0 * math.pi * 2.0 * freq_hz * t)
            + 0.10 * math.sin(2.0 * math.pi * 3.0 * freq_hz * t)
        )
        raw.append(sample * _envelope(i, total, fade))

    peak = max((abs(s) for s in raw), default=1.0) or 1.0
    scale = MAX_AMPLITUDE / peak
    return [max(-32767, min(32767, int(round(s * scale)))) for s in raw]


def main() -> None:
    samples: list[int] = []
    for freq_hz, duration_s, gap_s in BEEPS:
        samples.extend(_synth_beep(freq_hz, duration_s))
        samples.extend([0] * int(round(SAMPLE_RATE * gap_s)))

    out_path = (
        Path(__file__).resolve().parent.parent
        / "android"
        / "app"
        / "src"
        / "main"
        / "res"
        / "raw"
        / "rest_done.wav"
    )
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(struct.pack(f"<{len(samples)}h", *samples))

    print(f"Wrote {out_path} ({len(samples) / SAMPLE_RATE:.2f}s, {len(samples)} samples)")


if __name__ == "__main__":
    main()
