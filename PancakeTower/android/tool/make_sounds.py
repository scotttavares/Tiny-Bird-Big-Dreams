"""Writes the game's sound effects and music-box loop as WAV files in assets/audio.

Run from PancakeTower/android:  python tool/make_sounds.py
"""
import math, os, struct, wave

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
GAIN = 4.0  # the source volumes are quiet; the players turn it down again if needed


def osc(kind, phase):
    if kind == "triangle":
        x = (phase / (2 * math.pi)) % 1.0
        return 4 * abs(x - 0.5) - 1
    return math.sin(phase)


def tone(buf, start, freq, dur, kind="sine", vol=0.14, slide=None):
    """An oscillator with an exponential fade to silence, and an optional pitch slide."""
    n = int(dur * RATE)
    s0 = int(start * RATE)
    phase = 0.0
    for i in range(n):
        t = i / n
        f = freq * (slide / freq) ** t if slide else freq
        g = vol * (0.001 / vol) ** t
        phase += 2 * math.pi * f / RATE
        idx = s0 + i
        if idx < len(buf):
            buf[idx] += osc(kind, phase) * g


def write(name, buf, gain=GAIN):
    os.makedirs(OUT, exist_ok=True)
    fade = min(64, len(buf))
    for i in range(fade):  # no click at the very end
        buf[len(buf) - 1 - i] *= i / fade
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1, min(1, v * gain)) * 32767)) for v in buf))


def blank(seconds):
    return [0.0] * int(seconds * RATE)


def main():
    b = blank(0.13); tone(b, 0, 440, 0.11, "sine", 0.11, 280); write("drop", b)
    b = blank(0.14); tone(b, 0, 210, 0.12, "triangle", 0.16, 130); write("plop", b)
    b = blank(0.36); tone(b, 0, 340, 0.34, "sine", 0.12, 135); write("tumble", b)
    b = blank(0.08); tone(b, 0, 620, 0.06, "sine", 0.08, 760); write("click", b)
    for combo in range(2, 9):
        base = 523 + min(combo, 8) * 58
        b = blank(0.27)
        tone(b, 0, base, 0.13, "sine", 0.15, base * 1.25)
        tone(b, 0.065, base * 1.5, 0.18, "triangle", 0.12)
        write("perfect_%d" % combo, b)
    b = blank(0.43)
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5]):
        tone(b, i * 0.07, f, 0.2, "triangle", 0.12)
    write("levelup", b)

    melody = [
        523.25, 659.25, 783.99, 659.25, 698.46, 880.00, 783.99, 0,
        659.25, 587.33, 523.25, 587.33, 659.25, 0, 523.25, 0,
        587.33, 659.25, 783.99, 880.00, 1046.5, 880.00, 783.99, 0,
        698.46, 659.25, 587.33, 659.25, 523.25, 0, 0, 0,
    ]
    step = 0.28
    b = blank(len(melody) * step)
    for k, f in enumerate(melody):
        if not f:
            continue
        s0 = int(k * step * RATE)
        n = int(0.46 * RATE)
        p1 = p2 = 0.0
        for i in range(n):
            t = i / RATE
            if t < 0.025:
                g = 0.0001 + (0.045 - 0.0001) * (t / 0.025)
            else:
                g = 0.045 * (0.0008 / 0.045) ** min(1.0, (t - 0.025) / (0.42 - 0.025))
            p1 += 2 * math.pi * f / RATE
            p2 += 2 * math.pi * f * 2 / RATE
            b[(s0 + i) % len(b)] += (math.sin(p1) + osc("triangle", p2)) * g
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, "music.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1, min(1, v * GAIN)) * 32767)) for v in b))


if __name__ == "__main__":
    main()
