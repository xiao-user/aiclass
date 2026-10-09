#!/usr/bin/env python3
"""生成 App 里的音效（assets/sounds/*.wav）。

全部是原创合成的，不用任何外部素材。只用标准库，运行：

    python3 tools/sounds/generate.py            # 生成到 apps/pad/assets/sounds/
    python3 tools/sounds/generate.py --check    # 只检查现有文件（大小、时长、峰值、响度）

规格见 docs/product/05-experience-design.md 第 7 节：单声道、22.05 kHz、16 位，
每个 ≤ 40 KB、合计 ≤ 300 KB，峰值 ≤ -1 dBFS。
"""

from __future__ import annotations

import argparse
import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 22050
OUT = Path(__file__).resolve().parents[2] / "apps" / "pad" / "assets" / "sounds"

MAX_FILE_BYTES = 40 * 1024
MAX_TOTAL_BYTES = 300 * 1024
MAX_PEAK_DBFS = -1.0


def n_samples(seconds: float) -> int:
    return int(round(seconds * RATE))


def midi_hz(note: int) -> float:
    return 440.0 * 2 ** ((note - 69) / 12)


# 五声音阶里的音（C 大调，怎么叠都不难听）
C5, D5, E5, G5, A5 = (midi_hz(n) for n in (72, 74, 76, 79, 81))
C6, D6, E6, G6, A6 = (midi_hz(n) for n in (84, 86, 88, 91, 93))
C7 = midi_hz(96)


def mallet(freq: float, duration: float, tau: float, gain: float = 1.0) -> list[float]:
    """木琴 / 马林巴的一下：基音 + 约 4 倍和 9 倍的泛音，高的衰减得更快。"""
    out = []
    for i in range(n_samples(duration)):
        t = i / RATE
        attack = min(1.0, t / 0.002)
        v = (
            math.sin(2 * math.pi * freq * t) * math.exp(-t / tau)
            + 0.35 * math.sin(2 * math.pi * freq * 3.97 * t) * math.exp(-t / (tau * 0.28))
            + 0.12 * math.sin(2 * math.pi * freq * 9.2 * t) * math.exp(-t / (tau * 0.10))
        )
        out.append(gain * attack * v)
    return out


def bell(freq: float, duration: float, tau: float, gain: float = 1.0) -> list[float]:
    """铃铛：泛音不是整数倍，所以听起来是"叮"而不是"嘟"。"""
    partials = [(1.0, 1.0, 1.0), (2.0, 0.5, 0.7), (2.76, 0.35, 0.55), (5.4, 0.2, 0.34), (8.93, 0.1, 0.22)]
    out = []
    for i in range(n_samples(duration)):
        t = i / RATE
        attack = min(1.0, t / 0.001)
        v = sum(
            amp * math.sin(2 * math.pi * freq * ratio * t) * math.exp(-t / (tau * decay))
            for ratio, amp, decay in partials
        )
        out.append(gain * attack * v)
    return out


def mix(length: float, parts: list[tuple[float, list[float]]]) -> list[float]:
    """把几段声音按开始时间叠在一起。"""
    out = [0.0] * n_samples(length)
    for start, samples in parts:
        offset = n_samples(start)
        for i, v in enumerate(samples):
            if offset + i < len(out):
                out[offset + i] += v
    return out


def fade_out(samples: list[float], seconds: float) -> list[float]:
    n = min(len(samples), n_samples(seconds))
    out = list(samples)
    for i in range(n):
        out[len(out) - n + i] *= i_fade(i, n)
    return out


def i_fade(i: int, n: int) -> float:
    return 0.5 * (1 + math.cos(math.pi * i / max(1, n - 1)))


def one_pole_lowpass(samples: list[float], cutoff: float) -> list[float]:
    a = 1 - math.exp(-2 * math.pi * cutoff / RATE)
    out, y = [], 0.0
    for x in samples:
        y += a * (x - y)
        out.append(y)
    return out


def sweep(f0: float, f1: float, duration: float, shape: str, tau: float, attack: float, gain: float) -> list[float]:
    """频率从 f0 滑到 f1 的一个短音（指数滑动），shape 是 sine 或 triangle。"""
    out, phase = [], 0.0
    n = n_samples(duration)
    for i in range(n):
        t = i / RATE
        f = f0 * (f1 / f0) ** (i / max(1, n - 1))
        phase += 2 * math.pi * f / RATE
        if shape == "triangle":
            v = (2 / math.pi) * math.asin(math.sin(phase))
        else:
            v = math.sin(phase)
        out.append(gain * v * min(1.0, t / attack) * math.exp(-t / tau))
    return out


def whoosh_noise(duration: float, f0: float, f1: float, gain: float) -> list[float]:
    """带通噪声，中心频率从 f0 扫到 f1：翻页的"唰"。状态变量滤波器。"""
    rng = random.Random(7)
    out = []
    low = band = 0.0
    q = 0.9
    n = n_samples(duration)
    for i in range(n):
        x = rng.uniform(-1, 1)
        center = f0 * (f1 / f0) ** (i / max(1, n - 1))
        f = 2 * math.sin(math.pi * center / RATE)
        low += f * band
        high = x - low - q * band
        band += f * high
        envelope = math.sin(math.pi * i / max(1, n - 1)) ** 2
        out.append(gain * band * envelope)
    return out


def build() -> dict[str, list[float]]:
    sounds: dict[str, list[float]] = {}

    sounds["tap"] = sweep(1200, 700, 0.05, "triangle", tau=0.012, attack=0.002, gain=1.0)

    select = sweep(560, 320, 0.09, "sine", tau=0.022, attack=0.001, gain=1.0)
    rng = random.Random(3)
    for i in range(n_samples(0.002)):  # 木块被磕到的那一点点"咔"
        select[i] += rng.uniform(-0.25, 0.25) * (1 - i / n_samples(0.002))
    sounds["select"] = select

    sounds["correct"] = fade_out(
        mix(
            0.5,
            [
                (0.0, mallet(C5, 0.5, 0.16)),
                (0.09, mallet(G5, 0.41, 0.17)),
                (0.17, mallet(C7, 0.33, 0.09, gain=0.28)),
            ],
        ),
        0.12,
    )

    wrong = sweep(220, 150, 0.3, "triangle", tau=0.09, attack=0.006, gain=1.0)
    sounds["wrong"] = fade_out(one_pole_lowpass(wrong, 1100), 0.1)

    sounds["hint"] = fade_out(bell(880, 0.5, 0.16), 0.15)

    sounds["whoosh"] = whoosh_noise(0.2, 400, 2200, 1.0)

    arpeggio = [(0.085 * i, mallet(f, 0.9 - 0.085 * i, 0.15 + 0.03 * i)) for i, f in enumerate([C5, E5, G5, C6])]
    arpeggio.append((0.255, mallet(C7, 0.64, 0.14, gain=0.22)))
    sounds["complete"] = fade_out(mix(0.9, arpeggio), 0.2)

    sparkle = [
        (0.055 * i, bell(f, 0.6 - 0.055 * i, 0.07 if i < 5 else 0.16, gain=1.0))
        for i, f in enumerate([C6, D6, E6, G6, A6, C7])
    ]
    sounds["mastery"] = fade_out(mix(0.6, sparkle), 0.15)
    return sounds


# 每个声音的峰值（0～1）。wrong 比 correct 轻约 3 dB，不责备；tap 和 whoosh 最轻
PEAKS = {
    "tap": 0.30,
    "select": 0.45,
    "correct": 0.60,
    "wrong": 0.42,
    "hint": 0.50,
    "whoosh": 0.30,
    "complete": 0.65,
    "mastery": 0.60,
}


def normalize(samples: list[float], peak: float) -> list[float]:
    top = max(abs(v) for v in samples) or 1.0
    return [v * peak / top for v in samples]


def write(path: Path, samples: list[float]) -> None:
    data = b"".join(struct.pack("<h", max(-32768, min(32767, int(round(v * 32767))))) for v in samples)
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data)


def measure(path: Path) -> dict[str, float]:
    with wave.open(str(path), "rb") as f:
        assert f.getnchannels() == 1, "必须是单声道"
        assert f.getsampwidth() == 2, "必须是 16 位"
        assert f.getframerate() == RATE, f"必须是 {RATE} Hz"
        frames = f.readframes(f.getnframes())
    samples = struct.unpack(f"<{len(frames) // 2}h", frames)
    peak = max(abs(v) for v in samples) / 32768
    rms = math.sqrt(sum(v * v for v in samples) / len(samples)) / 32768
    return {
        "seconds": len(samples) / RATE,
        "peak_db": 20 * math.log10(peak) if peak else -120.0,
        "rms_db": 20 * math.log10(rms) if rms else -120.0,
        "bytes": path.stat().st_size,
    }


def check() -> bool:
    ok = True
    total = 0
    print(f"{'声音':<10}{'时长':>8}{'峰值':>10}{'RMS':>10}{'大小':>10}")
    for name in PEAKS:
        path = OUT / f"{name}.wav"
        if not path.exists():
            print(f"缺少 {path}")
            ok = False
            continue
        m = measure(path)
        total += m["bytes"]
        problems = []
        if m["bytes"] > MAX_FILE_BYTES:
            problems.append("超过 40 KB")
        if m["peak_db"] > MAX_PEAK_DBFS:
            problems.append("峰值超过 -1 dBFS")
        print(
            f"{name:<10}{m['seconds']:>7.2f}s{m['peak_db']:>8.1f}dB{m['rms_db']:>8.1f}dB"
            f"{m['bytes'] / 1024:>8.1f}KB  {'; '.join(problems)}"
        )
        ok = ok and not problems
    print(f"合计 {total / 1024:.1f} KB（上限 {MAX_TOTAL_BYTES // 1024} KB）")
    if total > MAX_TOTAL_BYTES:
        print("合计超过上限")
        ok = False
    return ok


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="只检查现有文件")
    args = parser.parse_args()
    if not args.check:
        OUT.mkdir(parents=True, exist_ok=True)
        for name, samples in build().items():
            write(OUT / f"{name}.wav", normalize(samples, PEAKS[name]))
    return 0 if check() else 1


if __name__ == "__main__":
    sys.exit(main())
