#!/usr/bin/env python3
"""Rebuild the five original KITE foley assets (NumPy/SciPy; no input recording).
The game preloads these mono PCM files; these dependencies are design-time only.
Guide: two marked events in 81171.mp4 (mono 48k AAC); mixed-track 65 ms
windows near the warning had ~3.5 kHz spectral centroids, the impacts ~1.4
kHz and much stronger low end. These are foley design targets, not stems.
No original waveform, melody, or proprietary asset is used or reconstructed.
Usage: python3 tools/generate_kite_audio.py [output_directory]
"""
from pathlib import Path
import sys
import wave
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
RNG = np.random.default_rng(7348902)
DEFAULT = Path(__file__).resolve().parents[1] / "assets" / "audio" / "kite"
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT

def timeline(sec):
    return np.arange(round(sec * SR)) / SR

def band(n, lo, hi):
    raw = RNG.standard_normal(n)
    filtered = sosfilt(butter(2, [lo, hi], fs=SR, btype="bandpass", output="sos"), raw)
    return filtered / max(1e-8, np.sqrt(np.mean(filtered**2)))

def chirp(t, hz):
    return np.sin(2 * np.pi / SR * np.cumsum(np.broadcast_to(hz, t.shape)))

def env(t, start, attack, decay):
    s = np.maximum(0, t - start)
    return -np.expm1(-s / attack) * np.exp(-s / decay)

def cloud(t, at, width):
    return np.exp(-0.5 * ((t - at) / width)**2)

def flutter(t, depth, f, modulation):
    return (1 - depth) + depth * (0.5 + 0.5 * np.sin(2 * np.pi * f * t + modulation))**2

def export(name, x, rms, loop_xfade=0):
    # All filtering and limiting happen offline. Keep headroom for layers mixing in 3D.
    x = sosfilt(butter(2, 48, fs=SR, btype="highpass", output="sos"), x)
    if loop_xfade:
        k = round(loop_xfade * SR)
        w = np.linspace(0, np.pi/2, k)
        head = x[:k] * np.sin(w) + x[-k:] * np.cos(w)
        x = np.concatenate((head, x[k:-k]))
    else:
        k = max(4, round(.002 * SR))
        x[:k] *= np.sin(np.linspace(0, np.pi/2, k))**2
        k = min(round(.025 * SR), len(x)//4)
        x[-k:] *= np.cos(np.linspace(0, np.pi/2, k))**2
    x *= rms / max(1e-8, np.sqrt(np.mean(x**2)))
    x = .76 * np.tanh(x/.76)
    pcm = np.rint(np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(OUT/(name + ".wav")), "wb") as file:
        file.setnchannels(1); file.setsampwidth(2); file.setframerate(SR)
        file.writeframes(pcm.tobytes())

def cast():
    t = timeline(.335)
    # Gust at arm extension, rustling vanes, then a second softer air shear.
    x = (.48*band(len(t),85,950) + .35*band(len(t),1250,5200))*env(t,0,.013,.091)
    for at, a in ((.022,.35),(.049,.24),(.079,.26),(.127,.13)):
        x += a * band(len(t), 2600, 8300)*env(t,at,.0025,.014)
    x += .22*band(len(t),420,1750)*cloud(t,.117,.037)
    export("cast",x,.021)

def fly():
    # A long gust loop with uneven wing strokes and soft high feather detail.
    k = .12
    t = timeline(1.8+k)
    flutter_env = np.full_like(t,.17)
    for at, power in ((.09,.77),(.31,.52),(.51,.90),(.70,.57),(.93,.84),
                       (1.19,.68),(1.44,.89),(1.64,.6),(1.89,.73)):
        flutter_env += power*cloud(t,at,.051) + .26*power*cloud(t,at+.070,.023)
    x = flutter_env*(.67*band(len(t),150,900)+.24*band(len(t),790,2250))
    x += flutter_env**2 * .23 * band(len(t),2600,7300)
    x += .065*band(len(t),3600,8900)*flutter(t,.60,14,1.5*np.sin(17*t))
    export("fly",x,.027,k)

def charge():
    t = timeline(.234)
    # Two overlapping, slightly inharmonic avian calls over a coarse, airy rasp;
    # never a pure UI chirp. Jitter and asymmetric flutter mimic a stressed reed.
    f0 = 1740 + 1760*(1-np.exp(-t/.025)) - 2850*t + 88*np.sin(2*np.pi*(18*t+14*t*t))
    reed = chirp(t,f0) + .24*chirp(t,2.007*f0) + .08*chirp(t,3.025*f0)
    air = band(len(t),1500,7000)
    x = env(t,0,.005,.080) * flutter(t,.32,39,.85*np.sin(t*39))*(.58*reed+.47*air)
    second = chirp(t,1950 + 540*np.exp(-((t-.075)/.035)**2) + 112*np.sin(145*t))
    x += env(t,.055,.012,.057)*(.22*second + .28*band(len(t),3000,6400))
    export("charge",x,.067)

def burst():
    t = timeline(.55)
    # Air impact (not a weapon sample): a soft low pop, close papery crack,
    # broad scattering shimmer, then staggered feather tail.
    x = .93*chirp(t,105+71*np.exp(-t/.040))*env(t,0,.004,.071)
    x += .64*band(len(t),145,1380)*env(t,0,.003,.091)
    x += .32*band(len(t),1700,7400)*env(t,.001,.002,.054)
    x += .26*band(len(t),660,2800)*env(t,.034,.014,.112)
    for at, level in ((.025,.26),(.068,.22),(.113,.14),(.181,.077),(.251,.05)):
        x += level*band(len(t),2850,8100)*env(t,at,.002,.024)
    export("burst",x,.132)

def recovery():
    t = timeline(.487)
    x = env(t,0,.039,.124)*(.54*band(len(t),310,1600)+.27*band(len(t),2400,6400))
    x += .07*band(len(t),550,2850)*cloud(t,.174,.079)
    export("recovery",x,.039)

if __name__ == "__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    cast(); fly(); charge(); burst(); recovery()
