#!/usr/bin/env python3
"""
Genera effetti sonori procedurali (.wav, 44100 Hz mono 16-bit) per FAMILY WAR
usando solo la libreria standard Python (math, wave, struct, random).
"""
import math
import os
import random
import struct
import wave

OUT_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/audio"
SAMPLE_RATE = 44100


def write_wav(filename: str, samples: list[float]) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    peak = max((abs(s) for s in samples), default=1.0)
    if peak > 0.95:
        scale = 0.92 / peak
        samples = [s * scale for s in samples]
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames.extend(struct.pack("<h", int(v * 32767)))
        wf.writeframes(bytes(frames))


def synth_gunshot(duration: float, punch_freq: float, tail_decay: float, noise_amp: float, sub_freq: float = 90.0) -> list[float]:
    n = int(SAMPLE_RATE * duration)
    out = []
    rng = random.Random(42)
    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        env_punch = math.exp(-t * 32.0)
        env_tail = math.exp(-t * tail_decay)
        freq = sub_freq + punch_freq * math.exp(-t * 45.0)
        tone = math.sin(2.0 * math.pi * freq * t) * env_punch
        white = rng.uniform(-1.0, 1.0)
        lp = lp * 0.65 + white * 0.35
        crack = (white * 0.5 + lp * 0.5) * noise_amp * env_tail
        click = math.sin(2.0 * math.pi * 1400.0 * t) * math.exp(-t * 140.0) * 0.4
        out.append(math.tanh((tone * 0.8 + crack + click) * 1.4))
    return out


def synth_sniper() -> list[float]:
    return synth_gunshot(0.45, 380.0, 9.5, 1.1, 75.0)


def synth_smg() -> list[float]:
    return synth_gunshot(0.14, 240.0, 22.0, 0.75, 110.0)


def synth_rifle() -> list[float]:
    return synth_gunshot(0.22, 310.0, 15.0, 0.9, 95.0)


def synth_shotgun() -> list[float]:
    return synth_gunshot(0.38, 220.0, 10.5, 1.25, 62.0)


def synth_pistol() -> list[float]:
    return synth_gunshot(0.17, 290.0, 18.0, 0.8, 120.0)


def synth_silenced() -> list[float]:
    n = int(SAMPLE_RATE * 0.12)
    out = []
    rng = random.Random(99)
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 35.0)
        thump = math.sin(2.0 * math.pi * (160.0 + 180.0 * math.exp(-t * 60.0)) * t) * env * 0.6
        hiss = rng.uniform(-1.0, 1.0) * math.exp(-t * 28.0) * 0.35
        out.append(thump + hiss)
    return out


def synth_bazooka() -> list[float]:
    n = int(SAMPLE_RATE * 0.55)
    out = []
    rng = random.Random(7)
    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        whoosh_env = math.sin(min(1.0, t / 0.12) * math.pi * 0.5) * math.exp(-t * 5.0)
        white = rng.uniform(-1.0, 1.0)
        lp = lp * 0.85 + white * 0.15
        thump = math.sin(2.0 * math.pi * (55.0 + 120.0 * math.exp(-t * 22.0)) * t) * math.exp(-t * 14.0)
        out.append(math.tanh((lp * 1.4 * whoosh_env + thump * 0.8) * 1.3))
    return out


def synth_explosion() -> list[float]:
    n = int(SAMPLE_RATE * 0.95)
    out = []
    rng = random.Random(101)
    lp1, lp2 = 0.0, 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 4.2)
        boom = math.sin(2.0 * math.pi * (42.0 + 90.0 * math.exp(-t * 16.0)) * t) * math.exp(-t * 6.0)
        w = rng.uniform(-1.0, 1.0)
        lp1 = lp1 * 0.92 + w * 0.08
        lp2 = lp2 * 0.72 + w * 0.28
        out.append(math.tanh((boom * 0.9 + lp1 * 1.8 * env + lp2 * 0.7 * math.exp(-t * 9.0)) * 1.4))
    return out


def synth_melee() -> list[float]:
    n = int(SAMPLE_RATE * 0.18)
    out = []
    rng = random.Random(17)
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.sin(min(1.0, t / 0.04) * math.pi * 0.5) * math.exp(-t * 18.0)
        swish = rng.uniform(-1.0, 1.0) * env * 0.45
        tone = math.sin(2.0 * math.pi * (380.0 - 220.0 * t / 0.18) * t) * env * 0.45
        out.append(swish + tone)
    return out


def synth_hitmarker(headshot: bool = False) -> list[float]:
    n = int(SAMPLE_RATE * (0.11 if headshot else 0.07))
    out = []
    f1 = 2200.0 if headshot else 1550.0
    f2 = 3100.0 if headshot else 1900.0
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * (38.0 if headshot else 55.0))
        sig = (math.sin(2.0 * math.pi * f1 * t) + 0.7 * math.sin(2.0 * math.pi * f2 * t)) * env * 0.55
        out.append(sig)
    return out


def synth_kill() -> list[float]:
    n = int(SAMPLE_RATE * 0.24)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 880.0 if t < 0.08 else 1320.0
        env = math.exp(-((t if t < 0.08 else t - 0.08) * 18.0))
        out.append(math.sin(2.0 * math.pi * f * t) * env * 0.55)
    return out


def synth_reload() -> list[float]:
    n = int(SAMPLE_RATE * 0.32)
    out = []
    rng = random.Random(55)
    for i in range(n):
        t = i / SAMPLE_RATE
        c1 = math.exp(-abs(t - 0.05) * 90.0) * (math.sin(2.0 * math.pi * 750.0 * t) + rng.uniform(-0.5, 0.5))
        c2 = math.exp(-abs(t - 0.22) * 80.0) * (math.sin(2.0 * math.pi * 1120.0 * t) + rng.uniform(-0.4, 0.4))
        out.append((c1 + c2) * 0.45)
    return out


def synth_ability_ready() -> list[float]:
    n = int(SAMPLE_RATE * 0.45)
    out = []
    notes = [523.25, 659.25, 783.99, 1046.5]
    for i in range(n):
        t = i / SAMPLE_RATE
        idx = min(3, int(t / 0.09))
        local_t = t - idx * 0.09
        f = notes[idx]
        env = math.exp(-local_t * 10.0)
        out.append(math.sin(2.0 * math.pi * f * t) * env * 0.45)
    return out


def synth_ability_activate() -> list[float]:
    n = int(SAMPLE_RATE * 0.5)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 220.0 + 700.0 * (t / 0.5)
        env = math.exp(-t * 4.5)
        s = math.sin(2.0 * math.pi * f * t) + 0.4 * math.sin(2.0 * math.pi * (f * 1.5) * t)
        out.append(s * env * 0.45)
    return out


def synth_flashbang() -> list[float]:
    n = int(SAMPLE_RATE * 1.2)
    out = []
    rng = random.Random(88)
    for i in range(n):
        t = i / SAMPLE_RATE
        ring = math.sin(2.0 * math.pi * 3400.0 * t) * math.exp(-t * 2.2) * 0.45
        blast = rng.uniform(-1.0, 1.0) * math.exp(-t * 14.0) * 0.7
        out.append(ring + blast)
    return out


def synth_step() -> list[float]:
    n = int(SAMPLE_RATE * 0.08)
    out = []
    rng = random.Random(12)
    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        w = rng.uniform(-1.0, 1.0)
        lp = lp * 0.8 + w * 0.2
        thud = math.sin(2.0 * math.pi * 95.0 * t) * math.exp(-t * 45.0)
        out.append((lp * 0.5 * math.exp(-t * 35.0) + thud * 0.5) * 0.7)
    return out


def main() -> None:
    write_wav("sniper.wav", synth_sniper())
    write_wav("smg.wav", synth_smg())
    write_wav("rifle.wav", synth_rifle())
    write_wav("shotgun.wav", synth_shotgun())
    write_wav("pistol.wav", synth_pistol())
    write_wav("silenced.wav", synth_silenced())
    write_wav("bazooka.wav", synth_bazooka())
    write_wav("explosion.wav", synth_explosion())
    write_wav("melee.wav", synth_melee())
    write_wav("hitmarker.wav", synth_hitmarker(False))
    write_wav("headshot.wav", synth_hitmarker(True))
    write_wav("kill.wav", synth_kill())
    write_wav("reload.wav", synth_reload())
    write_wav("ability_ready.wav", synth_ability_ready())
    write_wav("ability_activate.wav", synth_ability_activate())
    write_wav("flashbang.wav", synth_flashbang())
    write_wav("step.wav", synth_step())
    print(f"Generated {len(os.listdir(OUT_DIR))} WAV SFX files in {OUT_DIR}")


if __name__ == "__main__":
    main()
