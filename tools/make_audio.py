"""Renders every sound in assets/audio for Cloud Ranch.

All audio is synthesised from scratch by tools/audiokit.py (no samples, no
third-party recordings), so it is original and reproducible:

    python3 tools/make_audio.py          # needs numpy, scipy, soundfile

Sound effects are 16-bit mono WAV; the music loop is stereo Ogg Vorbis.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import audiokit as ak

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
KEY = 79  # G5 - the lullaby is in G major, so every chime agrees with the music
fx = ak.SFX(key=KEY, voice="kalimba", scale="major")
low = ak.SFX(key=KEY - 12, voice="marimba", scale="major")
bell = ak.SFX(key=KEY, voice="bell", scale="major")


def mono(parts):
    return ak._mono(parts)


SOUNDS = {
    # --- interface (tap layer)
    "tap": (low.tap(), dict(loud_db=-20)),
    "back": (low.back(), dict(loud_db=-20)),
    "toggle_on": (low.toggle(True), dict(loud_db=-20, max_len=0.25)),
    "toggle_off": (low.toggle(False), dict(loud_db=-20, max_len=0.25)),
    "pop": (fx.pop(1), dict(loud_db=-20, max_len=0.2)),
    "place": (mono([(low.land(), 0.0, -2.0), (fx.pop(0), 0.02, -6.0)]), dict(loud_db=-19, max_len=0.3)),
    # --- caring for clouds (success layer)
    "feed": (mono([(fx.squish(), 0.0, 0.0), (fx.pop(2), 0.07, -5.0)]), dict(loud_db=-18, max_len=0.4)),
    "collect": (mono([(fx.drop(), 0.0, -5.0), (bell.chime(1), 0.02, -2.0), (bell.chime(3), 0.09, -5.0)]), dict(loud_db=-17, max_len=0.6, verb=0.15)),
    "pick": (mono([(fx.pop(2), 0.0, 0.0), (fx.pickup(1), 0.03, -6.0)]), dict(loud_db=-19, max_len=0.3)),
    "grow": (mono([(fx.mallet(0), 0.0, 0.0), (fx.mallet(2), 0.08, 0.0), (fx.mallet(4), 0.16, 0.0), (bell.chime(4), 0.24, -4.0)]), dict(loud_db=-16, max_len=1.0, verb=0.2)),
    "mix": (mono([(fx.whoosh(True), 0.0, -4.0), (bell.chime(0), 0.12, -3.0), (bell.chime(2), 0.2, -3.0)]), dict(loud_db=-17, max_len=0.9, verb=0.2)),
    "egg_ready": (mono([(bell.chime(2), 0.0, 0.0), (bell.chime(4), 0.12, 0.0)]), dict(loud_db=-16, max_len=0.8, verb=0.25)),
    "hatch": (bell.perfect(), dict(loud_db=-15, verb=0.3)),
    "discover": (bell.star(1), dict(loud_db=-17, verb=0.25)),
    "unlock": (bell.unlock(), dict(loud_db=-15, verb=0.25)),
    "restore": (bell.win(), dict(loud_db=-15, verb=0.3)),
    # --- "not like that" (failure layer: soft, never harsh - nothing is ever lost here)
    "nope": (low.error(), dict(loud_db=-23, max_len=0.3)),
}

# Ambience layer: a slow lullaby with a warm pad, like a breeze over the islands.
THEME = dict(
    bpm=84, root=55, mode="major", bars=16, seed=71, prog=[0, 3, 5, 4, 0, 5, 3, 4],
    reverb=dict(decay=1.8, bright=0.5, wet_db=-8), peak_db=-5.0,
    tracks=[
        dict(type="pad", gain=-23, send=0.55, kw=dict(cutoff=1400.0)),
        dict(type="bass", pattern="rootfifth", gain=-15),
        dict(type="arp", inst="kalimba", pattern="broken8", gain=-19, oct=1, send=0.35),
        dict(type="melody", inst="bell", style="calm", gain=-18, oct=1, send=0.4),
        dict(type="drums", pattern="shaker", gain=-24),
    ],
)


def main():
    os.makedirs(OUT, exist_ok=True)
    print(f"{'sound':16s} {'sec':>5s} {'peak':>7s} {'rms':>7s} {'centroid':>9s}")
    for name, (raw, opts) in SOUNDS.items():
        x = ak.finish_sfx(raw, **opts)
        assert np.isfinite(x).all() and len(x) > 200, name
        ak.save_wav(os.path.join(OUT, name + ".wav"), x)
        st = ak.stats(x)
        print(f"{name:16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")
    song = ak.Song(THEME).render()
    assert np.isfinite(song).all()
    ak.save_ogg(os.path.join(OUT, "theme.ogg"), song)
    st = ak.stats(song)
    print(f"{'theme (music)':16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")


if __name__ == "__main__":
    main()
