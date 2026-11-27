#!/usr/bin/env python3
"""
Generatore DSP procedurale ad alta fedeltà (.wav, 44100 Hz 16-bit) per FAMILY WAR (v4).
Include:
- Filtri Biquad RBJ a 2 poli (lowpass, bandpass, highpass) privi di artefatti
- Riflessioni acustiche esterne Nuketown (multi-tap slapback filtrato)
- Armi stratificate (sub-bass punch + crack supersonico + meccanica otturatore/leva + Dragon's Breath incendiario per il pompa di Don Micio)
- Hitmarker CoD/Krunker ultra-nitido, Headshot crunch+bell, Kill medal, Hurt thud, Burn sizzle, Heartbeat & Character Swap.
"""
import math
import os
import random
import struct
import wave

OUT_DIR = "/home/antigravity/MirkoVanzetto/family-war/godot/assets/audio"
SAMPLE_RATE = 44100


def write_wav(filename: str, samples: list[float], target_peak: float = 0.94) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    # Remove any DC offset
    if samples:
        mean = sum(samples) / len(samples)
        samples = [s - mean for s in samples]
    peak = max((abs(s) for s in samples), default=1.0)
    if peak > 0.0005:
        scale = target_peak / peak
        samples = [s * scale for s in samples]
    # Short 3ms cosine fade-out to prevent end clicks
    fade_n = min(len(samples) // 4, int(SAMPLE_RATE * 0.004))
    for i in range(fade_n):
        idx = len(samples) - 1 - i
        samples[idx] *= 0.5 * (1.0 - math.cos(math.pi * i / max(1, fade_n)))

    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames.extend(struct.pack("<h", int(v * 32767)))
        wf.writeframes(bytes(frames))


def biquad(samples: list[float], mode: str, freq: float, q: float = 0.707) -> list[float]:
    """RBJ Audio EQ Cookbook 2-pole biquad filter ('lp', 'hp', 'bp')."""
    freq = max(20.0, min(SAMPLE_RATE * 0.46, freq))
    w0 = 2.0 * math.pi * freq / SAMPLE_RATE
    cos_w0 = math.cos(w0)
    sin_w0 = math.sin(w0)
    alpha = sin_w0 / (2.0 * max(0.1, q))

    if mode == "lp":
        b0 = (1.0 - cos_w0) * 0.5
        b1 = 1.0 - cos_w0
        b2 = (1.0 - cos_w0) * 0.5
    elif mode == "hp":
        b0 = (1.0 + cos_w0) * 0.5
        b1 = -(1.0 + cos_w0)
        b2 = (1.0 + cos_w0) * 0.5
    else:  # 'bp'
        b0 = alpha
        b1 = 0.0
        b2 = -alpha

    a0 = 1.0 + alpha
    a1 = -2.0 * cos_w0
    a2 = 1.0 - alpha

    b0 /= a0
    b1 /= a0
    b2 /= a0
    a1 /= a0
    a2 /= a0

    out = [0.0] * len(samples)
    x1 = x2 = y1 = y2 = 0.0
    for i, x0 in enumerate(samples):
        y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1
        x1 = x0
        y2 = y1
        y1 = y0
        out[i] = y0
    return out


def add_urban_tail(samples: list[float], mix: float = 0.22) -> list[float]:
    """Simulates Nuketown street/house early reflections & warm outdoor acoustic tail."""
    n = len(samples)
    taps = [
        (int(0.013 * SAMPLE_RATE), 0.46),
        (int(0.029 * SAMPLE_RATE), -0.34),
        (int(0.047 * SAMPLE_RATE), 0.25),
        (int(0.079 * SAMPLE_RATE), 0.17),
        (int(0.123 * SAMPLE_RATE), -0.11),
        (int(0.178 * SAMPLE_RATE), 0.07),
    ]
    wet = [0.0] * n
    for delay, gain in taps:
        for i in range(delay, n):
            wet[i] += samples[i - delay] * gain
    wet = biquad(wet, "lp", 2400.0, 0.7)
    wet = biquad(wet, "hp", 110.0, 0.7)
    return [samples[i] + wet[i] * mix for i in range(n)]


def soft_saturate(samples: list[float], drive: float = 1.45) -> list[float]:
    norm = math.tanh(drive)
    return [math.tanh(s * drive) / norm for s in samples]


def make_noise(n: int, seed: int) -> list[float]:
    rng = random.Random(seed)
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def make_mech_clack(n: int, t_start: float, f1: float, f2: float, amp: float, seed: int) -> list[float]:
    """Crisp metallic firearm action clack (bolt, slide, lever, magazine catch)."""
    out = [0.0] * n
    i0 = int(t_start * SAMPLE_RATE)
    if i0 >= n:
        return out
    dur_n = min(n - i0, int(0.065 * SAMPLE_RATE))
    rng = random.Random(seed)
    raw = [rng.uniform(-1.0, 1.0) for _ in range(dur_n)]
    metal_bp1 = biquad(raw, "bp", f1, 3.2)
    metal_bp2 = biquad(raw, "bp", f2, 4.5)
    dt = 1.0 / SAMPLE_RATE
    for k in range(dur_n):
        lt = k * dt
        env = math.exp(-lt * 95.0)
        ping = math.sin(2.0 * math.pi * f2 * lt) * math.exp(-lt * 130.0) * 0.35
        out[i0 + k] = (metal_bp1[k] * 0.85 + metal_bp2[k] * 0.75 + ping) * env * amp
    return out


def synth_layered_firearm(
    duration: float,
    f_start: float,
    f_sub: float,
    sub_decay: float,
    mid_freq: float,
    mid_decay: float,
    crack_freq: float,
    tail_lp: float,
    tail_decay: float,
    tail_amp: float,
    urban_mix: float,
    drive: float,
    clacks: list[tuple],
    seed: int,
) -> list[float]:
    n = int(SAMPLE_RATE * duration)
    dt = 1.0 / SAMPLE_RATE
    noise = make_noise(n, seed)
    mid_blast = biquad(noise, "bp", mid_freq, 1.15)
    crack_layer = biquad(noise, "bp", crack_freq, 1.8)
    tail_layer = biquad(biquad(noise, "lp", tail_lp, 0.75), "hp", 75.0, 0.7)

    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i * dt
        # 1. Phase-integrated sub-bass chest thump
        freq = f_sub + (f_start - f_sub) * math.exp(-t * 68.0)
        phase += 2.0 * math.pi * freq * dt
        sub = math.sin(phase) * math.exp(-t * sub_decay)

        # 2. Warm resonant low-mid barrel bark
        bark = mid_blast[i] * math.exp(-t * mid_decay) * 1.35

        # 3. Supersonic muzzle snap (first 12ms)
        snap = crack_layer[i] * math.exp(-t * 135.0) * 1.55

        # 4. Gunpowder gas expansion tail
        gas_env = (1.0 - math.exp(-t * 320.0)) * math.exp(-t * tail_decay)
        tail = tail_layer[i] * gas_env * tail_amp

        out[i] = sub * 1.15 + bark + snap + tail

    for (ct, cf1, cf2, camp, cseed) in clacks:
        cl = make_mech_clack(n, ct, cf1, cf2, camp, cseed)
        for i in range(n):
            out[i] += cl[i]

    out = soft_saturate(out, drive)
    if urban_mix > 0.001:
        out = add_urban_tail(out, urban_mix)
    return out


def synth_sniper() -> list[float]:
    # Heavy .338 Lapua Magnum cannon + canyon echo + 3-stage bolt-action cycle!
    return synth_layered_firearm(
        duration=0.72,
        f_start=380.0,
        f_sub=46.0,
        sub_decay=14.5,
        mid_freq=340.0,
        mid_decay=22.0,
        crack_freq=2650.0,
        tail_lp=1850.0,
        tail_decay=6.8,
        tail_amp=1.35,
        urban_mix=0.32,
        drive=1.65,
        clacks=[
            (0.25, 1320.0, 2680.0, 0.34, 101),  # Bolt handle lift
            (0.33, 1680.0, 3420.0, 0.42, 102),  # Bolt pull + brass eject
            (0.45, 1420.0, 2890.0, 0.38, 103),  # Bolt push forward & lock
        ],
        seed=11,
    )


def synth_shotgun() -> list[float]:
    # Don Micio's Incendiary Winchester 12-Gauge ("Dragon's Breath" boom + fire whoosh/crackle + lever rack!)
    base = synth_layered_firearm(
        duration=0.60,
        f_start=260.0,
        f_sub=44.0,
        sub_decay=13.5,
        mid_freq=290.0,
        mid_decay=18.5,
        crack_freq=2100.0,
        tail_lp=1650.0,
        tail_decay=7.8,
        tail_amp=1.45,
        urban_mix=0.26,
        drive=1.60,
        clacks=[
            (0.21, 1180.0, 2450.0, 0.44, 201),  # Lever swing down
            (0.31, 1520.0, 3120.0, 0.46, 202),  # Lever snap up
        ],
        seed=44,
    )
    # Layer fiery Dragon's Breath flame roar + magnesium spark crackles!
    n = len(base)
    rng = random.Random(404)
    raw = make_noise(n, 405)
    flame = biquad(raw, "bp", 1380.0, 1.4)
    hiss = biquad(raw, "hp", 3600.0, 0.8)
    dt = 1.0 / SAMPLE_RATE
    for i in range(n):
        t = i * dt
        f_env = math.sin(min(1.0, t / 0.04) * math.pi * 0.5) * math.exp(-t * 9.5)
        crackle = (1.0 if rng.random() < 0.012 * math.exp(-t * 5.0) else 0.0) * rng.uniform(-0.55, 0.55)
        base[i] += (flame[i] * 0.42 + hiss[i] * 0.22) * f_env + crackle * 0.25
    return soft_saturate(base, 1.25)


def synth_rifle() -> list[float]:
    return synth_layered_firearm(
        duration=0.28,
        f_start=330.0,
        f_sub=68.0,
        sub_decay=24.0,
        mid_freq=460.0,
        mid_decay=32.0,
        crack_freq=2450.0,
        tail_lp=2100.0,
        tail_decay=13.5,
        tail_amp=1.05,
        urban_mix=0.22,
        drive=1.48,
        clacks=[(0.038, 1850.0, 3600.0, 0.30, 301)],
        seed=33,
    )


def synth_smg() -> list[float]:
    return synth_layered_firearm(
        duration=0.16,
        f_start=340.0,
        f_sub=88.0,
        sub_decay=34.0,
        mid_freq=560.0,
        mid_decay=44.0,
        crack_freq=2750.0,
        tail_lp=2300.0,
        tail_decay=22.0,
        tail_amp=0.88,
        urban_mix=0.15,
        drive=1.40,
        clacks=[(0.026, 2050.0, 3950.0, 0.28, 302)],
        seed=22,
    )


def synth_pistol() -> list[float]:
    return synth_layered_firearm(
        duration=0.23,
        f_start=360.0,
        f_sub=78.0,
        sub_decay=28.0,
        mid_freq=520.0,
        mid_decay=36.0,
        crack_freq=2550.0,
        tail_lp=2050.0,
        tail_decay=16.5,
        tail_amp=0.95,
        urban_mix=0.20,
        drive=1.45,
        clacks=[(0.034, 2150.0, 4200.0, 0.34, 303)],
        seed=55,
    )


def synth_silenced() -> list[float]:
    # Clean tactical suppressed USP-S 'thwip-pchh'
    n = int(SAMPLE_RATE * 0.15)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 99)
    baffle_gas = biquad(raw, "bp", 3200.0, 1.5)
    low_puff = biquad(raw, "lp", 520.0, 0.9)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i * dt
        freq = 72.0 + 220.0 * math.exp(-t * 95.0)
        phase += 2.0 * math.pi * freq * dt
        sub = math.sin(phase) * math.exp(-t * 46.0) * 0.85
        gas = baffle_gas[i] * math.exp(-t * 38.0) * 0.72
        puff = low_puff[i] * math.exp(-t * 32.0) * 0.55
        out[i] = sub + gas + puff
    cl = make_mech_clack(n, 0.024, 2350.0, 4600.0, 0.36, 991)
    for i in range(n):
        out[i] += cl[i]
    return soft_saturate(out, 1.32)


def synth_bazooka() -> list[float]:
    n = int(SAMPLE_RATE * 0.65)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 7)
    roar = biquad(raw, "lp", 780.0, 0.85)
    jet = biquad(raw, "bp", 2150.0, 1.2)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i * dt
        env = math.sin(min(1.0, t / 0.055) * math.pi * 0.5) * math.exp(-t * 4.4)
        freq = 44.0 + 135.0 * math.exp(-t * 24.0)
        phase += 2.0 * math.pi * freq * dt
        thump = math.sin(phase) * math.exp(-t * 12.0) * 0.95
        out[i] = thump + (roar[i] * 1.35 + jet[i] * 0.75) * env
    return add_urban_tail(soft_saturate(out, 1.45), 0.24)


def synth_explosion() -> list[float]:
    n = int(SAMPLE_RATE * 1.25)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 101)
    rumble = biquad(raw, "lp", 240.0, 0.85)
    mid_blast = biquad(raw, "bp", 680.0, 0.9)
    debris = biquad(raw, "bp", 2600.0, 1.6)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i * dt
        freq = 32.0 + 105.0 * math.exp(-t * 18.0)
        phase += 2.0 * math.pi * freq * dt
        sub = math.sin(phase) * math.exp(-t * 4.6) * 1.25
        r_env = math.exp(-t * 3.1)
        m_env = math.exp(-t * 6.8)
        d_env = math.exp(-t * 10.5)
        out[i] = sub + rumble[i] * 1.85 * r_env + mid_blast[i] * 1.15 * m_env + debris[i] * 0.80 * d_env
    return add_urban_tail(soft_saturate(out, 1.60), 0.28)


def synth_melee() -> list[float]:
    n = int(SAMPLE_RATE * 0.20)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 17)
    whoosh = biquad(raw, "bp", 1250.0, 1.4)
    blade = biquad(raw, "bp", 3800.0, 3.2)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i * dt
        env = math.sin(min(1.0, t / 0.032) * math.pi * 0.5) * math.exp(-t * 16.0)
        freq = 440.0 - 260.0 * (t / 0.20)
        phase += 2.0 * math.pi * freq * dt
        out[i] = (whoosh[i] * 1.2 + blade[i] * 0.45 + math.sin(phase) * 0.48) * env
    return soft_saturate(out, 1.25)


def synth_hitmarker(headshot: bool = False) -> list[float]:
    """Iconic CoD BO3 / Krunker double-tick tactile hitmarker + crunchy helmet DING for headshots."""
    dur = 0.19 if headshot else 0.062
    n = int(SAMPLE_RATE * dur)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 303)
    snap_hi = biquad(raw, "bp", 2450.0, 2.2)
    snap_mid = biquad(raw, "bp", 1180.0, 1.8)
    out = [0.0] * n
    for i in range(n):
        t = i * dt
        # Primary ultra-tight CoD tick + 9ms secondary micro-tick
        e1 = math.exp(-t * 165.0)
        t2 = max(0.0, t - 0.009)
        e2 = (1.0 if t >= 0.009 else 0.0) * math.exp(-t2 * 190.0) * 0.58
        punch = math.sin(2.0 * math.pi * 1520.0 * t) * math.exp(-t * 125.0) * 0.55
        tick = (snap_hi[i] * 1.15 + snap_mid[i] * 0.85) * (e1 + e2) + punch
        if headshot:
            # Crunchy helmet crack + shimmering metallic bell
            crunch = snap_hi[i] * math.exp(-abs(t - 0.012) * 140.0) * 0.85
            bell = (
                math.sin(2.0 * math.pi * 2680.0 * t) * 0.58
                + math.sin(2.0 * math.pi * 4020.0 * t) * 0.40
                + math.sin(2.0 * math.pi * 5380.0 * t) * 0.22
            ) * math.exp(-t * 21.0)
            out[i] = tick * 0.85 + crunch + bell
        else:
            out[i] = tick
    return soft_saturate(out, 1.38)


def synth_kill() -> list[float]:
    # Satisfying BO3 elimination sub-thump + bright two-note chord sting!
    n = int(SAMPLE_RATE * 0.34)
    dt = 1.0 / SAMPLE_RATE
    out = [0.0] * n
    sub_phase = 0.0
    for i in range(n):
        t = i * dt
        sub_f = 62.0 + 90.0 * math.exp(-t * 35.0)
        sub_phase += 2.0 * math.pi * sub_f * dt
        sub = math.sin(sub_phase) * math.exp(-t * 16.0) * 0.45
        if t < 0.072:
            lt = t
            chord = (
                math.sin(2 * math.pi * 987.77 * t) * 0.55
                + math.sin(2 * math.pi * 1479.98 * t) * 0.35
                + math.sin(2 * math.pi * 1975.53 * t) * 0.25
            ) * math.exp(-lt * 18.0)
        else:
            lt = t - 0.072
            chord = (
                math.sin(2 * math.pi * 1318.51 * t) * 0.55
                + math.sin(2 * math.pi * 1975.53 * t) * 0.42
                + math.sin(2 * math.pi * 2637.02 * t) * 0.28
            ) * math.exp(-lt * 11.5)
        out[i] = sub + chord
    return soft_saturate(out, 1.22)


def synth_reload() -> list[float]:
    n = int(SAMPLE_RATE * 0.42)
    out = [0.0] * n
    for ct, f1, f2, amp, s in [
        (0.02, 1150.0, 2450.0, 0.72, 501),  # Magazine release click
        (0.16, 680.0, 1680.0, 0.95, 502),   # Heavy magazine seat slap
        (0.30, 1580.0, 3450.0, 0.88, 503),  # Crisp steel bolt catch release
    ]:
        cl = make_mech_clack(n, ct, f1, f2, amp, s)
        for i in range(n):
            out[i] += cl[i]
    return soft_saturate(out, 1.30)


def synth_ability_ready() -> list[float]:
    n = int(SAMPLE_RATE * 0.48)
    dt = 1.0 / SAMPLE_RATE
    notes = [587.33, 739.99, 880.0, 1174.66]
    out = [0.0] * n
    for i in range(n):
        t = i * dt
        idx = min(3, int(t / 0.085))
        lt = t - idx * 0.085
        f = notes[idx]
        env = (1.0 - math.exp(-lt * 180.0)) * math.exp(-lt * 9.5)
        out[i] = (math.sin(2.0 * math.pi * f * t) + 0.35 * math.sin(4.0 * math.pi * f * t)) * env * 0.52
    return soft_saturate(out, 1.15)


def synth_ability_activate() -> list[float]:
    n = int(SAMPLE_RATE * 0.54)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 707)
    whoosh = biquad(raw, "bp", 1650.0, 1.3)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i * dt
        f = 180.0 + 680.0 * ((t / 0.54) ** 0.75)
        phase += 2.0 * math.pi * f * dt
        env = math.sin(min(1.0, t / 0.04) * math.pi * 0.5) * math.exp(-t * 4.2)
        synth = math.sin(phase) * 0.55 + math.sin(phase * 1.5) * 0.32 + math.sin(phase * 2.0) * 0.18
        out[i] = (synth + whoosh[i] * 0.45) * env
    return soft_saturate(out, 1.28)


def synth_flashbang() -> list[float]:
    n = int(SAMPLE_RATE * 1.15)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 88)
    pop = biquad(raw, "bp", 1950.0, 1.1)
    out = [0.0] * n
    for i in range(n):
        t = i * dt
        ring = (math.sin(2.0 * math.pi * 3350.0 * t) * 0.38 + math.sin(2.0 * math.pi * 6700.0 * t) * 0.12) * math.exp(-t * 2.4)
        blast = pop[i] * math.exp(-t * 16.0) * 1.25
        out[i] = ring + blast
    return soft_saturate(out, 1.25)


def synth_step() -> list[float]:
    n = int(SAMPLE_RATE * 0.085)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 12)
    gravel = biquad(raw, "bp", 920.0, 1.2)
    heel = biquad(raw, "lp", 220.0, 0.8)
    out = [0.0] * n
    for i in range(n):
        t = i * dt
        thud = math.sin(2.0 * math.pi * 86.0 * t) * math.exp(-t * 52.0) * 0.65
        scuff = gravel[i] * math.exp(-t * 42.0) * 0.55 + heel[i] * math.exp(-t * 36.0) * 0.45
        out[i] = thud + scuff
    return soft_saturate(out, 1.20)


def synth_hurt() -> list[float]:
    """Visceral CoD body/kevlar bullet impact thud when local player takes damage."""
    n = int(SAMPLE_RATE * 0.14)
    dt = 1.0 / SAMPLE_RATE
    raw = make_noise(n, 616)
    cloth = biquad(raw, "bp", 980.0, 1.4)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i * dt
        freq = 52.0 + 145.0 * math.exp(-t * 72.0)
        phase += 2.0 * math.pi * freq * dt
        chest = math.sin(phase) * math.exp(-t * 30.0) * 0.95
        snap = cloth[i] * math.exp(-t * 55.0) * 0.85
        out[i] = chest + snap
    return soft_saturate(out, 1.42)


def synth_burn_tick() -> list[float]:
    """Crisp fiery sizzle + flame flare when Don Micio's burn DoT ticks."""
    n = int(SAMPLE_RATE * 0.22)
    dt = 1.0 / SAMPLE_RATE
    rng = random.Random(717)
    raw = make_noise(n, 718)
    sizzle = biquad(raw, "bp", 3400.0, 1.5)
    whoosh = biquad(raw, "bp", 780.0, 1.2)
    out = [0.0] * n
    for i in range(n):
        t = i * dt
        env = math.sin(min(1.0, t / 0.025) * math.pi * 0.5) * math.exp(-t * 11.5)
        pop = (rng.uniform(-0.8, 0.8) if rng.random() < 0.028 else 0.0) * env
        out[i] = (sizzle[i] * 0.95 + whoosh[i] * 0.85) * env + pop
    return soft_saturate(out, 1.32)


def synth_heartbeat() -> list[float]:
    """Deep CoD critical-HP 'lub-dub' heartbeat."""
    n = int(SAMPLE_RATE * 0.46)
    dt = 1.0 / SAMPLE_RATE
    out = [0.0] * n
    p1 = p2 = 0.0
    for i in range(n):
        t = i * dt
        # Lub at t=0.01s
        f1 = 46.0 + 36.0 * math.exp(-t * 40.0)
        p1 += 2.0 * math.pi * f1 * dt
        lub = math.sin(p1) * math.sin(min(1.0, t / 0.02) * math.pi * 0.5) * math.exp(-t * 16.0)
        # Dub at t=0.19s
        dub = 0.0
        if t >= 0.19:
            lt = t - 0.19
            f2 = 52.0 + 42.0 * math.exp(-lt * 45.0)
            p2 += 2.0 * math.pi * f2 * dt
            dub = math.sin(p2) * math.sin(min(1.0, lt / 0.018) * math.pi * 0.5) * math.exp(-lt * 19.0) * 0.82
        out[i] = lub + dub
    return soft_saturate(out, 1.25)


def synth_char_swap() -> list[float]:
    """Tactical gear lock + specialist confirmation chime on mid-match character swap."""
    n = int(SAMPLE_RATE * 0.32)
    dt = 1.0 / SAMPLE_RATE
    out = make_mech_clack(n, 0.01, 950.0, 2350.0, 0.65, 808)
    for i in range(n):
        t = i * dt
        if t >= 0.045:
            lt = t - 0.045
            chord = (
                math.sin(2.0 * math.pi * 659.25 * lt) * 0.45
                + math.sin(2.0 * math.pi * 987.77 * lt) * 0.38
                + math.sin(2.0 * math.pi * 1318.51 * lt) * 0.25
            ) * math.exp(-lt * 10.5)
            out[i] += chord
    return soft_saturate(out, 1.20)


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
    write_wav("hurt.wav", synth_hurt())
    write_wav("burn_tick.wav", synth_burn_tick())
    write_wav("heartbeat.wav", synth_heartbeat())
    write_wav("char_swap.wav", synth_char_swap())
    print(f"Generated {len([f for f in os.listdir(OUT_DIR) if f.endswith('.wav')])} v4 WAV SFX files in {OUT_DIR}")


if __name__ == "__main__":
    main()
