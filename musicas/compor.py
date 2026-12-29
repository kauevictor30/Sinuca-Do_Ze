"""Músicas originais da radiola: 2 pagodes, 2 forrós e 2 sertanejos, alternando.
Tudo composto aqui e sintetizado (sem samples nem soundfont), então pode ir em qualquer loja.

Uso: python3 musicas/compor.py [título]   (precisa de numpy e ffmpeg; grava em musicas/boteco/)

Melodia: "C5.3" = dó 5 por 3 semicolcheias, "r2" = pausa de 2. Cada string é um compasso.
"""
import subprocess
import sys
from functools import lru_cache
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).parent / "boteco"
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
CHORDS = {"": [0, 4, 7], "m": [0, 3, 7], "7": [0, 4, 7, 10], "dim": [0, 3, 6, 9]}
rng = np.random.default_rng(2010)


def midi(name):
    n = NAMES[name[0]] + name.count("#") - name.count("b")
    return n + 12 * (int(name[-1]) + 1)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def split_chord(c):
    root = c[:2] if len(c) > 1 and c[1] in "#b" else c[0]
    return midi(root + "3") % 12, CHORDS[c[len(root):]]


# ---------- Instrumentos ----------

def fade(s, attack=0.002, release=0.02):
    n = len(s)
    a, r = max(1, int(attack * SR)), max(1, int(release * SR))
    s = s.copy()
    s[:a] *= np.linspace(0, 1, a)[: min(a, n)]
    s[-r:] *= np.linspace(1, 0, r)[-min(r, n):]
    return s


@lru_cache(None)
def pluck(m, dur, bright=0.5, sustain=0.996):
    """Corda dedilhada (Karplus-Strong): um sopro de ruído que gira na corda e vai amaciando."""
    f = hz(m)
    size = max(2, int(SR / f))
    ring = rng.uniform(-1, 1, size)
    for _ in range(int((1 - bright) * 8)):
        ring = 0.5 * (ring + np.roll(ring, 1))
    ring -= ring.mean()
    ring /= np.abs(ring).max()
    loops = int(dur * SR / size) + 3
    out = np.empty((loops, size))
    keep = sustain ** (110.0 / f * 2 + 0.5)
    for i in range(loops):
        out[i] = ring
        ring = keep * (0.75 * ring + 0.25 * np.roll(ring, 1))
    raw = out.ravel()
    # O período inteiro desafina a corda; reamostrar põe a nota no lugar (o filtro atrasa 0,25).
    at = np.arange(int(dur * SR)) * f * (size + 0.25) / SR
    return fade(np.interp(at, np.arange(len(raw)), raw), 0.001, 0.03)


@lru_cache(None)
def sanfona(m, dur, soft=False):
    """Palhetas: duas vozes levemente desafinadas (o "choro" da sanfona) e uma oitava acima."""
    t = np.arange(int((dur + 0.05) * SR)) / SR
    s = np.zeros_like(t)
    for mult, cents, vol in [(1, -5, 1.0), (1, 6, 0.9), (2, 2, 0.35)]:
        f = hz(m) * mult * 2 ** (cents / 1200)
        for k in range(1, 15):
            if f * k > 9000:
                break
            body = 1.0 / (1 + (f * k / 2200) ** 2)
            s += vol * body / k ** 0.75 * np.sin(2 * np.pi * f * k * t + k * mult)
    swell = 1 + 0.06 * np.sin(2 * np.pi * 5.2 * t)
    return fade(s * swell * (0.1 if soft else 0.17), 0.025, 0.06)


@lru_cache(None)
def flauta(m, dur):
    t = np.arange(int((dur + 0.04) * SR)) / SR
    vib = 0.10 * np.minimum(1, t * 3) * np.sin(2 * np.pi * 5 * t)
    ph = 2 * np.pi * np.cumsum(hz(m) * 2 ** (vib / 12)) / SR
    s = np.sin(ph) + 0.32 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph) + 0.04 * np.sin(4 * ph)
    return fade(s * 0.4 * (0.85 + 0.15 * np.exp(-t * 8)), 0.03, 0.05)


def cavaco(m, dur):
    return pluck(m, max(dur, 0.35), 0.8, 0.985) * 0.6


def viola(m, dur):
    """Viola caipira: cordas em par, uma oitava acima da outra."""
    d = max(dur * 1.5, 0.7)
    return pluck(m, d, 0.75, 0.996) * 0.5 + pluck(m + 12, d, 0.7, 0.992) * 0.25


def violao(m, dur):
    return pluck(m, max(dur, 0.5), 0.45, 0.994) * 0.5


def baixo(m, dur):
    t = np.arange(int(dur * SR)) / SR
    s = np.sin(2 * np.pi * hz(m) * t) + 0.6 * np.sin(4 * np.pi * hz(m) * t) + 0.35 * np.sin(6 * np.pi * hz(m) * t)
    return fade(s * np.exp(-t * 2.2) * 0.55, 0.006, 0.04)


# Corda dedilhada some rápido; palheta e sopro seguram a nota. Aqui todos solam na mesma altura.
SOLO = {flauta: 0.75, sanfona: 1.15, cavaco: 2.6, viola: 3.0, violao: 2.6}

# ---------- Percussão ----------

def tambor(f, drop, decay, dur=0.45, slap=0.0):
    t = np.arange(int(dur * SR)) / SR
    s = np.sin(2 * np.pi * np.cumsum(f + drop * np.exp(-t * 35)) / SR) * np.exp(-t * decay)
    return fade(s + slap * rng.uniform(-1, 1, len(t)) * np.exp(-t * 130), 0.001)


def chiado(decay, dur, tone=0.0):
    """Percussão de metal/semente, curtinha; tone soma um tinido."""
    t = np.arange(int(dur * SR)) / SR
    noise = np.diff(rng.uniform(-1, 1, len(t) + 1)) * 0.5
    ring = np.sin(2 * np.pi * 5200 * t) + 0.7 * np.sin(2 * np.pi * 7850 * t)
    return fade((noise + tone * ring) * np.exp(-t * decay), 0.001, 0.004)


def tinido(decay):
    t = np.arange(int(0.3 * SR)) / SR
    return fade(sum(a * np.sin(2 * np.pi * f * t) for f, a in [(4100, 1), (6730, 0.6), (9300, 0.3)]) * np.exp(-t * decay), 0.001)


KIT = {
    "surdo": tambor(62, 30, 6, 0.5), "surdo2": tambor(82, 30, 10, 0.35),
    "tanta": tambor(130, 50, 13, 0.3, 0.15), "tamborim": tambor(640, 200, 60, 0.08, 0.5),
    "pand": chiado(60, 0.06, 0.12), "pand2": chiado(30, 0.11, 0.2),
    "zab": tambor(68, 45, 9, 0.4, 0.1), "bacalhau": tambor(330, 80, 45, 0.1, 0.9),
    "tri": tinido(70), "tri2": tinido(14),
    "bumbo": tambor(55, 70, 11, 0.35, 0.05), "aro": tambor(820, 100, 55, 0.08, 0.35),
    "ganza": chiado(70, 0.05),
}

# ---------- Levadas: instrumento -> [(passo, volume)] num compasso ----------

def hits(steps, vol):
    return [(s, vol) for s in steps]


LEVADAS = {
    "samba": {
        "drums": {"surdo2": hits([0, 8], 0.2), "surdo": hits([4, 12], 0.42), "tanta": hits([3, 6, 7, 11, 14, 15], 0.3),
                  "tamborim": hits([2, 5, 7, 10, 13, 15], 0.16),
                  "pand": hits([1, 2, 4, 5, 7, 9, 10, 12, 13, 15], 0.16), "pand2": hits([0, 3, 6, 8, 11, 14], 0.22)},
        "chord": (cavaco, 72, [0, 3, 6, 8, 10, 13], 1.5, 0.62),
        "bass": [(0, 0, 3), (3, 7, 1), (4, 0, 4), (8, 7, 3), (11, 4, 1), (12, 0, 4)],
    },
    "baiao": {
        "drums": {"zab": hits([0, 3, 8, 11], 0.42), "bacalhau": hits([4, 6, 12, 14], 0.2),
                  "tri": hits([0, 1, 3, 4, 5, 7, 8, 9, 11, 12, 13, 15], 0.05), "tri2": hits([2, 6, 10, 14], 0.075)},
        "chord": (lambda m, d: sanfona(m, d, True), 60, [2, 6, 10, 14], 1.2, 0.5),
        "bass": [(0, 0, 3), (3, 7, 4), (8, 0, 3), (11, 7, 4)],
    },
    "xote": {
        "drums": {"zab": hits([0, 6, 8], 0.4), "bacalhau": hits([4, 12, 15], 0.22),
                  "tri": hits([0, 1, 3, 4, 5, 7, 8, 9, 11, 12, 13, 15], 0.04), "tri2": hits([2, 6, 10, 14], 0.06)},
        "chord": (lambda m, d: sanfona(m, d, True), 60, [2, 6, 10, 14], 1.3, 0.5),
        "bass": [(0, 0, 4), (6, 7, 2), (8, 0, 4), (12, 7, 4)],
    },
    "guarania": {
        "drums": {"ganza": hits([4, 8], 0.08)},
        "chord": (violao, 57, [2, 4, 6, 8, 10], 3, 0.6),
        "bass": [(0, 0, 4), (4, 7, 4), (8, 7, 4)],
    },
    "sofrencia": {
        "drums": {"bumbo": hits([0, 6, 8], 0.38), "aro": hits([4, 12], 0.35), "ganza": hits(range(0, 16, 2), 0.09)},
        "chord": (violao, 57, [0, 4, 6, 10, 12, 14], 3, 0.6),
        "bass": [(0, 0, 6), (6, 0, 2), (8, 7, 4), (12, 0, 4)],
    },
}

# ---------- Músicas ----------
# form: (parte, instrumento da melodia, segunda voz em terças?)

SONGS = [
    {"title": "Saideira", "beat": "samba", "bpm": 92, "scale": "C D E F G A B",
     "form": [("A", flauta, 0), ("A", cavaco, 0), ("B", flauta, 1), ("A", flauta, 1), ("B", cavaco, 1), ("A", flauta, 1)],
     "A": ("C A7 Dm G7 C A7 D7,G7 C", """r2 G4.2 C5.2 E5.3 D5.1 C5.2 E5.4 | r2 E5.2 G5.2 F5.3 E5.1 C#5.2 A4.4
        | r2 A4.2 D5.2 F5.3 E5.1 D5.2 F5.4 | r2 D5.2 F5.2 A5.3 G5.1 F5.2 D5.4 | r2 G4.2 C5.2 E5.3 D5.1 C5.2 G5.4
        | r2 G5.2 A5.2 G5.3 E5.1 C#5.2 E5.4 | F#5.3 E5.3 D5.2 F5.3 D5.3 B4.2 | C5.6 G4.2 C5.8"""),
     "B": ("F F#dim C A7 Dm G7 C C,G7", """A5.3 A5.3 G5.2 F5.3 A5.5 | A5.3 A5.3 F#5.2 Eb5.3 C5.5 | G5.3 G5.3 E5.2 C5.3 E5.5
        | G5.3 G5.3 E5.2 C#5.3 A4.5 | r2 A4.2 D5.2 F5.2 A5.3 F5.3 D5.2 | r2 B4.2 D5.2 F5.2 G5.3 F5.3 D5.2
        | E5.3 D5.3 C5.2 E5.3 G5.5 | C5.4 r4 G4.2 A4.2 B4.4""")},
    {"title": "Poeira no Salão", "beat": "baiao", "bpm": 106, "scale": "G A B C D E F",
     "form": [("A", sanfona, 0), ("A", sanfona, 1), ("B", sanfona, 0), ("B", sanfona, 1), ("A", viola, 0), ("B", sanfona, 1), ("A", sanfona, 1)],
     "A": ("G G F G C G D7 G", """G4.2 B4.2 D5.2 F5.3 E5.3 D5.4 | D5.2 E5.2 D5.2 B4.3 G4.3 B4.4 | A4.2 C5.2 F5.2 E5.3 C5.3 A4.4
        | G4.2 B4.2 D5.2 B4.6 r4 | C5.2 E5.2 G5.2 A5.3 G5.3 E5.4 | D5.2 E5.2 D5.2 B4.3 G4.3 B4.4
        | F#5.2 E5.2 D5.2 C5.3 A4.3 F#4.4 | G4.6 r2 G4.4 r4"""),
     "B": ("C G D7 G C G D7 G", """E5.3 E5.3 G5.2 E5.2 C5.2 E5.4 | D5.3 D5.3 G5.2 D5.2 B4.2 D5.4 | C5.3 C5.3 D5.2 C5.2 A4.2 C5.4
        | B4.3 D5.3 G5.2 D5.8 | E5.1 F5.1 G5.2 E5.2 C5.2 E5.2 G5.2 A5.4 | G5.1 A5.1 G5.2 D5.2 B4.2 D5.2 B4.2 G4.4
        | A4.2 C5.2 D5.2 F#5.2 A5.3 F#5.3 D5.2 | G5.6 r2 G4.4 r4""")},
    {"title": "Moda da Porteira", "beat": "guarania", "bpm": 126, "scale": "A B C# D E F# G#",
     "form": [("A", viola, 1), ("B", viola, 1), ("A", sanfona, 1), ("B", viola, 1), ("A", viola, 1)],
     "A": ("A A E7 E7 E7 E7 A A7 D D A A E7 E7 A A", """C#5.4 E5.4 A5.4 | G#5.2 A5.2 E5.8 | D5.4 E5.4 G#5.4 | F#5.2 E5.2 D5.8
        | B4.4 D5.4 E5.4 | D5.2 C#5.2 B4.8 | C#5.4 B4.4 A4.4 | C#5.4 E5.4 G5.4 | F#5.6 E5.2 F#5.4 | A5.4 F#5.4 D5.4
        | E5.6 D5.2 E5.4 | A5.4 E5.4 C#5.4 | D5.4 C#5.4 B4.4 | G#4.4 B4.4 D5.4 | C#5.4 B4.2 G#4.2 A4.4 | A4.8 r4"""),
     "B": ("D D A A E7 E7 A A7 D D A A E7 E7 A A", """A5.6 F#5.2 A5.4 | F#5.4 D5.8 | E5.6 C#5.2 E5.4 | C#5.4 A4.8
        | B4.4 C#5.4 D5.4 | E5.4 G#5.4 B5.4 | A5.8 E5.4 | G5.4 E5.4 C#5.4 | D5.2 E5.2 F#5.4 A5.4 | F#5.4 D5.8
        | C#5.2 D5.2 E5.4 A5.4 | E5.4 C#5.8 | D5.4 B4.4 G#4.4 | B4.4 D5.4 G#5.4 | A5.8 E5.4 | A4.8 r4""")},
    {"title": "Fiado Só Amanhã", "beat": "samba", "bpm": 98, "scale": "A B C D E F G",
     "form": [("A", cavaco, 0), ("A", flauta, 0), ("B", flauta, 1), ("A", cavaco, 1), ("B", flauta, 1), ("A", flauta, 0)],
     "A": ("Am Am Dm Dm E7 E7 Am E7", """r2 A4.2 C5.2 E5.3 D5.1 C5.2 E5.4 | r2 E5.2 A5.2 G5.3 E5.1 C5.2 A4.4
        | r2 A4.2 D5.2 F5.3 E5.1 D5.2 F5.4 | r2 F5.2 A5.2 G5.3 F5.1 E5.2 D5.4 | r2 E5.2 G#5.2 B5.3 A5.1 G#5.2 E5.4
        | r2 D5.2 F5.2 E5.3 D5.1 B4.2 G#4.4 | A4.3 C5.3 E5.2 A5.3 E5.3 C5.2 | B4.6 r2 E5.2 D5.2 B4.4"""),
     "B": ("Dm G7 C F Bdim E7 Am Am", """F5.3 F5.3 A5.2 F5.3 D5.5 | F5.3 F5.3 G5.2 D5.3 B4.5 | E5.3 E5.3 G5.2 E5.3 C5.5
        | C5.3 C5.3 F5.2 C5.3 A4.5 | D5.3 D5.3 F5.2 D5.3 B4.5 | E5.3 D5.3 B4.2 G#4.3 B4.5
        | A4.2 B4.2 C5.2 E5.2 A5.3 G5.3 E5.2 | A4.6 r2 A4.4 r4""")},
    {"title": "Xote do Zé", "beat": "xote", "bpm": 84, "scale": "D E F# G A B C#",
     "form": [("A", sanfona, 0), ("B", sanfona, 1), ("A", flauta, 1), ("B", sanfona, 1), ("A", sanfona, 1)],
     "A": ("D A7 A7 D D7 G A7 D", """F#5.4 F#5.2 E5.2 D5.4 A4.4 | C#5.4 C#5.2 D5.2 E5.8 | G5.4 G5.2 F#5.2 E5.4 C#5.4
        | D5.4 E5.2 F#5.2 A5.8 | A5.4 A5.2 G5.2 F#5.4 C5.4 | B4.4 D5.2 G5.2 B5.8 | A5.4 G5.2 E5.2 C#5.4 E5.4 | D5.8 r8"""),
     "B": ("G D A7 D G D A7 D", """B5.3 A5.1 G5.4 D5.4 G5.4 | A5.3 G5.1 F#5.4 D5.4 F#5.4 | G5.3 F#5.1 E5.4 C#5.4 E5.4
        | F#5.4 E5.2 D5.2 A4.8 | B4.2 D5.2 G5.4 B5.4 G5.4 | A4.2 D5.2 F#5.4 A5.4 F#5.4
        | E5.2 F#5.2 G5.2 E5.2 C#5.4 A4.4 | D5.8 r8""")},
    {"title": "Sofrência no Balcão", "beat": "sofrencia", "bpm": 84, "scale": "G A B C D E F#",
     "form": [("A", sanfona, 0), ("B", sanfona, 1), ("A", violao, 1), ("B", sanfona, 1), ("B", sanfona, 1)],
     "A": ("G D Em C G D C D", """r4 B4.2 D5.2 G5.4 F#5.2 G5.2 | A5.6 F#5.2 D5.8 | r4 E5.2 G5.2 B5.4 A5.2 G5.2 | E5.6 D5.2 C5.8
        | r4 B4.2 D5.2 G5.4 F#5.2 G5.2 | A5.6 B5.2 A5.4 F#5.4 | G5.4 E5.4 C5.4 E5.4 | D5.8 r4 D5.2 F#5.2"""),
     "B": ("C D Bm Em C D G G", """G5.4 G5.2 E5.2 G5.4 C6.4 | A5.6 F#5.2 A5.4 D5.4 | F#5.4 F#5.2 D5.2 F#5.4 B5.4 | G5.6 E5.2 B4.8
        | C5.2 E5.2 G5.4 E5.4 C5.4 | D5.2 F#5.2 A5.4 F#5.4 D5.4 | B5.4 A5.2 G5.2 D5.4 B4.4 | G4.8 r8""")},
]


def second_voice(m, scale, chord):
    """Terça abaixo, na escala. Se bater com o acorde do momento, desce para a nota dele mais perto."""
    notes = [n for n in range(m - 1, m - 10, -1) if n % 12 in scale]
    low = notes[1]
    tones = {(chord[0] + i) % 12 for i in chord[1]}
    if low % 12 not in tones and m % 12 in tones:
        low = next(n for n in range(m - 3, m - 10, -1) if n % 12 in tones)
    return low


def render(song):
    beat = LEVADAS[song["beat"]]
    bar_len = 12 if song["beat"] == "guarania" else 16
    step = 60.0 / song["bpm"] / 4
    parts = {}
    for p in "AB":
        chords = [[split_chord(c) for c in bar.split(",")] for bar in song[p][0].split()]
        bars = [[(tok[0] == "r" and (None, int(tok[1:]))) or (tok.split(".")[0], int(tok.split(".")[1]))
                 for tok in bar.split()] for bar in song[p][1].split("|")]
        assert len(chords) == len(bars), (song["title"], p)
        for i, bar in enumerate(bars):
            assert sum(n for _, n in bar) == bar_len, (song["title"], p, i + 1)
        parts[p] = list(zip(chords, bars))
    scale = {midi(n + "4") % 12 for n in song["scale"].split()}

    # Introdução: os 4 últimos compassos da parte A só na levada; fim: um acorde longo.
    plan = [(c, [(None, bar_len)], None, 0) for c, _ in parts["A"][-4:]]
    for p, lead, duo in song["form"]:
        plan += [(c, m, lead, duo) for c, m in parts[p]]
    total = int((len(plan) * bar_len * step + 4.0) * SR)
    mix = np.zeros((total, 2))

    def put(at, sig, vol, pan=0.0):
        i = max(0, int((at + rng.normal(0, 0.003)) * SR)) # mão de gente: nunca cravado
        sig = sig[: total - i] * vol
        mix[i:i + len(sig), 0] += sig * (1 - max(pan, 0))
        mix[i:i + len(sig), 1] += sig * (1 + min(pan, 0))

    def chord_notes(chord, base):
        return [base + (chord[0] + i - base) % 12 for i in chord[1]]

    pans = {"tamborim": 0.4, "pand": -0.35, "pand2": -0.35, "tri": 0.45, "tri2": 0.45, "ganza": 0.4, "bacalhau": -0.2, "tanta": 0.2}
    for b, (chords, melody, lead, duo) in enumerate(plan):
        t0 = b * bar_len * step
        def now(s):
            return chords[min(len(chords) - 1, s * len(chords) // bar_len)]
        for name, steps in beat["drums"].items():
            for s, v in steps:
                put(t0 + s * step, KIT[name], v * rng.uniform(0.82, 1.05), pans.get(name, 0.0))
        play, base, steps, length, vol = beat["chord"]
        for s in steps:
            for k, n in enumerate(sorted(chord_notes(now(s), base))):
                put(t0 + s * step + k * 0.006, play(n, length * step), vol * rng.uniform(0.85, 1.05), 0.3)
        for s, up, length in beat["bass"]:
            root, kind = now(s)
            fifth = 6 if 6 in kind else 7
            up = fifth if up == 7 else (kind[1] if up == 4 else 0)
            put(t0 + s * step, baixo(33 + (root + up - 33) % 12, length * step), 0.30)
        s = 0
        for name, length in melody:
            if name:
                m, dur = midi(name), length * step * 0.94
                v = 0.62 * SOLO[lead] * rng.uniform(0.9, 1.05)
                put(t0 + s * step, lead(m, dur), v, -0.12)
                if duo:
                    put(t0 + s * step, lead(second_voice(m, scale, now(s)), dur), v * 0.6, 0.12)
            s += length
    end = len(plan) * bar_len * step
    last = plan[-1][0][-1]
    for k, n in enumerate(sorted(chord_notes(last, 55))):
        put(end + k * 0.03, viola(n, 1.6), 0.6)
    put(end, baixo(33 + (last[0] - 33) % 12, 2.0), 0.35)
    put(end, KIT["surdo"], 0.35)
    return np.tanh(mix / np.percentile(np.abs(mix), 99.7) * 0.8)


def main():
    OUT.mkdir(exist_ok=True)
    for song in SONGS:
        if len(sys.argv) > 1 and sys.argv[1] not in song["title"]:
            continue
        pcm = (render(song) * 30000).astype("<i2").tobytes()
        out = OUT / (song["title"] + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                        "-af", "loudnorm=I=-17:TP=-1.5:LRA=9", "-ar", str(SR), "-c:a", "libvorbis", "-q:a", "3",
                        "-metadata", "title=" + song["title"], "-metadata", "artist=Bar do Zé", str(out)], input=pcm, check=True)
        print(out.name, "%.0f s" % (len(pcm) / 4 / SR), out.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
