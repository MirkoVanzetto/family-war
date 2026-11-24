#!/usr/bin/env python3
"""
Genera effetti sonori procedurali (.wav, 44100 Hz mono 16-bit) per FAMILY WAR (v3)
con integrazione di fase reale, transienti meccanici (otturatore cecchino, leva pompa,
carrello pistola) e conferme hitmarker / headshot / kill ad alto impatto stile Krunker/CoD.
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
    if peak > 0.001:
        scale = 0.94 / peak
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


def synth_gunshot(
    duration: float,
    start_freq: float,
    sub_freq: float,
    punch_decay: float,
    tail_decay: float,
    noise_amp: float,
    mech_time: float = 0.0,
    mech_freq: float = 1350.0,
    seed: int = 42,
) -> list[float]:
    n = int(SAMPLE_RATE * duration)
    out = []
    rng = random.Random(seed)
    phase = 0.0
    lp_fast = 0.0
    lp_body = 0.0
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        # True phase-integrated acoustic chest thump
        freq = sub_freq + (start_freq - sub_freq) * math.exp(-t * 58.0)
        phase += 2.0 * math.pi * freq * dt
        sub_body = math.sin(phase) * math.exp(-t * punch_decay)

        # Supersonic muzzle crack + warm gunpowder tail
        w = rng.uniform(-1.0, 1.0)
        lp_fast = lp_fast * 0.42 + w * 0.58
        lp_body = lp_body * 0.86 + w * 0.14
        snap = (w - lp_body) * math.exp(-t * 95.0) * 1.15
        tail = (lp_fast * 0.55 + lp_body * 0.75) * noise_amp * math.exp(-t * tail_decay)

        # Firing pin / bolt metallic transient
        pin = math.sin(2.0 * math.pi * 2150.0 * t) * math.exp(-t * 180.0) * 0.42
        mech = 0.0
        if mech_time > 0.0 and t >= mech_time:
            mt = t - mech_time
            mech += math.sin(2.0 * math.pi * mech_freq * mt) * math.exp(-mt * 85.0) * 0.36
            if mt > 0.085:
                mt2 = mt - 0.085
                mech += math.sin(2.0 * math.pi * (mech_freq * 1.32) * mt2) * math.exp(-mt2 * 90.0) * 0.34

        sig = math.tanh((sub_body * 1.15 + snap + tail + pin + mech) * 1.45)
        out.append(sig)
    return out


def synth_sniper() -> list[float]:
    # Heavy .338 Lapua boom + supersonic crack + crisp bolt-action cycle!
    return synth_gunshot(0.62, 420.0, 56.0, 18.0, 7.8, 1.35, mech_time=0.28, mech_freq=1480.0, seed=11)


def synth_smg() -> list[float]:
    return synth_gunshot(0.14, 310.0, 105.0, 36.0, 25.0, 0.85, mech_time=0.032, mech_freq=1950.0, seed=22)


def synth_rifle() -> list[float]:
    return synth_gunshot(0.24, 350.0, 82.0, 26.0, 14.5, 1.05, mech_time=0.045, mech_freq=1720.0, seed=33)


def synth_shotgun() -> list[float]:
    # Deep 12-gauge chest cannon + lever-action metallic rack!
    return synth_gunshot(0.50, 280.0, 50.0, 16.0, 9.2, 1.45, mech_time=0.22, mech_freq=1220.0, seed=44)


def synth_pistol() -> list[float]:
    return synth_gunshot(0.19, 360.0, 98.0, 30.0, 17.5, 0.92, mech_time=0.04, mech_freq=2100.0, seed=55)


def synth_silenced() -> list[float]:
    n = int(SAMPLE_RATE * 0.13)
    out = []
    rng = random.Random(99)
    phase = 0.0
    lp = 0.0
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        freq = 120.0 + 240.0 * math.exp(-t * 85.0)
        phase += 2.0 * math.pi * freq * dt
        thump = math.sin(phase) * math.exp(-t * 42.0) * 0.78
        w = rng.uniform(-1.0, 1.0)
        lp = lp * 0.55 + w * 0.45
        hiss = lp * math.exp(-t * 36.0) * 0.48
        slide = math.sin(2.0 * math.pi * 2400.0 * t) * math.exp(-abs(t - 0.025) * 150.0) * 0.25
        out.append(math.tanh((thump + hiss + slide) * 1.35))
    return out


def synth_bazooka() -> list[float]:
    n = int(SAMPLE_RATE * 0.58)
    out = []
    rng = random.Random(7)
    lp = 0.0
    phase = 0.0
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        whoosh_env = math.sin(min(1.0, t / 0.09) * math.pi * 0.5) * math.exp(-t * 4.8)
        white = rng.uniform(-1.0, 1.0)
        lp = lp * 0.84 + white * 0.16
        freq = 48.0 + 130.0 * math.exp(-t * 24.0)
        phase += 2.0 * math.pi * freq * dt
        thump = math.sin(phase) * math.exp(-t * 13.0)
        out.append(math.tanh((lp * 1.55 * whoosh_env + thump * 0.95) * 1.35))
    return out


def synth_explosion() -> list[float]:
    n = int(SAMPLE_RATE * 1.05)
    out = []
    rng = random.Random(101)
    lp1, lp2 = 0.0, 0.0
    phase = 0.0
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        env = math.exp(-t * 3.8)
        freq = 36.0 + 95.0 * math.exp(-t * 18.0)
        phase += 2.0 * math.pi * freq * dt
        boom = math.sin(phase) * math.exp(-t * 5.2)
        w = rng.uniform(-1.0, 1.0)
        lp1 = lp1 * 0.93 + w * 0.07
        lp2 = lp2 * 0.70 + w * 0.30
        out.append(math.tanh((boom * 1.1 + lp1 * 1.9 * env + lp2 * 0.85 * math.exp(-t * 9.5)) * 1.5))
    return out


def synth_melee() -> list[float]:
    n = int(SAMPLE_RATE * 0.19)
    out = []
    rng = random.Random(17)
    phase = 0.0
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        env = math.sin(min(1.0, t / 0.035) * math.pi * 0.5) * math.exp(-t * 17.0)
        swish = rng.uniform(-1.0, 1.0) * env * 0.52
        freq = 420.0 - 240.0 * (t / 0.19)
        phase += 2.0 * math.pi * freq * dt
        tone = math.sin(phase) * env * 0.52
        out.append(swish + tone)
    return out


def synth_hitmarker(headshot: bool = False) -> list[float]:
    # Classic CoD/Krunker punchy 'thock' + crisp metallic 'DING!' for headshots!
    dur = 0.16 if headshot else 0.068
    n = int(SAMPLE_RATE * dur)
    out = []
    rng = random.Random(303)
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        thock = rng.uniform(-1.0, 1.0) * math.exp(-t * 140.0) * 0.75
        body = math.sin(2.0 * math.pi * 1680.0 * t) * math.exp(-t * 85.0) * 0.65
        if headshot:
            bell = (
                math.sin(2.0 * math.pi * 2750.0 * t) * 0.65
                + math.sin(2.0 * math.pi * 4120.0 * t) * 0.45
            ) * math.exp(-t * 24.0)
            out.append(math.tanh((thock * 0.7 + body * 0.5 + bell) * 1.35))
        else:
            out.append(math.tanh((thock + body) * 1.4))
    return out


def synth_kill() -> list[float]:
    n = int(SAMPLE_RATE * 0.28)
    out = []
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        if t < 0.075:
            lt = t
            sig = (math.sin(2 * math.pi * 987.77 * t) + 0.5 * math.sin(2 * math.pi * 1975.5 * t)) * math.exp(-lt * 20.0)
        else:
            lt = t - 0.075
            sig = (math.sin(2 * math.pi * 1479.98 * t) + 0.6 * math.sin(2 * math.pi * 2959.96 * t)) * math.exp(-lt * 14.0)
        out.append(sig * 0.55)
    return out


def synth_reload() -> list[float]:
    n = int(SAMPLE_RATE * 0.38)
    out = []
    rng = random.Random(55)
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        c1 = math.exp(-max(0.0, t - 0.03) * 85.0) * (1.0 if t >= 0.03 else 0.0) * (math.sin(2 * math.pi * 820.0 * t) + rng.uniform(-0.6, 0.6))
        c2 = math.exp(-max(0.0, t - 0.19) * 75.0) * (1.0 if t >= 0.19 else 0.0) * (math.sin(2 * math.pi * 1180.0 * t) + rng.uniform(-0.5, 0.5))
        c3 = math.exp(-max(0.0, t - 0.29) * 90.0) * (1.0 if t >= 0.29 else 0.0) * (math.sin(2 * math.pi * 1640.0 * t) + rng.uniform(-0.4, 0.4))
        out.append((c1 + c2 + c3) * 0.48)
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
        out.append(math.sin(2.0 * math.pi * f * t) * env * 0.48)
    return out


def synth_ability_activate() -> list[float]:
    n = int(SAMPLE_RATE * 0.5)
    out = []
    phase = 0.0
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        f = 220.0 + 720.0 * (t / 0.5)
        phase += 2.0 * math.pi * f * dt
        env = math.exp(-t * 4.5)
        s = math.sin(phase) + 0.4 * math.sin(phase * 1.5)
        out.append(s * env * 0.48)
    return out


def synth_flashbang() -> list[float]:
    n = int(SAMPLE_RATE * 1.2)
    out = []
    rng = random.Random(88)
    for i in range(n):
        t = i / SAMPLE_RATE
        ring = math.sin(2.0 * math.pi * 3400.0 * t) * math.exp(-t * 2.2) * 0.45
        blast = rng.uniform(-1.0, 1.0) * math.exp(-t * 14.0) * 0.72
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
