import argparse
import secrets
import wave
import numpy as np


def random_interval_lfo(
    n_samples: int,
    sample_rate: int,
    min_interval_s: float,
    max_interval_s: float,
    min_freq_hz: float,
    max_freq_hz: float,
    rng: np.random.Generator,
    floor: float = 0.0,
) -> np.ndarray:
    """
    Generate a [floor, 1.0] volume envelope using a phase-continuous sine wave
    whose modulation rate smoothly glides between random frequencies over random intervals.
    """
    freq_per_sample = np.empty(n_samples, dtype=np.float64)
    current_freq = rng.uniform(min_freq_hz, max_freq_hz)
    idx = 0

    while idx < n_samples:
        interval_s = rng.uniform(min_interval_s, max_interval_s)
        seg_len = max(1, int(round(interval_s * sample_rate)))
        end = min(n_samples, idx + seg_len)
        next_freq = rng.uniform(min_freq_hz, max_freq_hz)

        # Glide smoothly from current_freq to next_freq across this interval
        freq_per_sample[idx:end] = np.linspace(
            current_freq, next_freq, end - idx, endpoint=False
        )
        current_freq = next_freq
        idx = end

    phase = np.cumsum(2.0 * np.pi * freq_per_sample / sample_rate)
    unipolar = 0.5 * (1.0 - np.cos(phase))
    return floor + (1.0 - floor) * unipolar


def generate_brown_noise(
    n_samples: int,
    rng: np.random.Generator,
    leak: float = 0.002,
) -> np.ndarray:
    """Generate leaky-integrated brown noise to avoid heavy random-walk drift."""
    white = rng.standard_normal(n_samples)
    brown = np.empty(n_samples, dtype=np.float64)
    state = 0.0

    for i in range(n_samples):
        state = (1.0 - leak) * state + white[i]
        brown[i] = state

    brown -= np.mean(brown)
    rms = np.sqrt(np.mean(brown ** 2))
    return brown / rms if rms > 0 else brown


def generate_pink_noise(n_samples: int, rng: np.random.Generator) -> np.ndarray:
    """Generate pink noise using the Paul Kellett filter approximation."""
    white = rng.standard_normal(n_samples)
    b0 = b1 = b2 = b3 = b4 = b5 = b6 = 0.0
    pink = np.empty(n_samples, dtype=np.float64)

    for i in range(n_samples):
        w = white[i]
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        pink[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.05
        b6 = w * 0.115926

    pink -= np.mean(pink)
    rms = np.sqrt(np.mean(pink ** 2))
    return pink / rms if rms > 0 else pink


def generate_white_noise(n_samples: int, rng: np.random.Generator) -> np.ndarray:
    """Generate zero-mean, unit-RMS white noise."""
    white = rng.standard_normal(n_samples)
    white -= np.mean(white)
    rms = np.sqrt(np.mean(white ** 2))
    return white / rms if rms > 0 else white


def render_mix(
    duration_ms: float,
    sample_rate: int = 24000,
    seed: int | None = None,
) -> np.ndarray:
    if duration_ms <= 0:
        raise ValueError("Duration in milliseconds must be greater than 0.")

    rng = np.random.default_rng(seed)
    n_samples = max(1, int(round((duration_ms / 1000.0) * sample_rate)))

    # 1. Brown noise + slow-to-moderate random-interval sine modulation (intervals x3)
    brown = generate_brown_noise(n_samples, rng)
    brown_lfo = random_interval_lfo(
        n_samples=n_samples,
        sample_rate=sample_rate,
        min_interval_s=18.0,
        max_interval_s=60.4,
        min_freq_hz=0.2,
        max_freq_hz=0.9,
        rng=rng,
        floor=0.25,
    )
    brown_track = brown * brown_lfo

    # 2. Pink noise + slightly faster random-interval sine modulation (intervals x3)
    pink = generate_pink_noise(n_samples, rng)
    pink_lfo = random_interval_lfo(
        n_samples=n_samples,
        sample_rate=sample_rate,
        min_interval_s=12,
        max_interval_s=19.0,
        min_freq_hz=0.5,
        max_freq_hz=1.6,
        rng=rng,
        floor=0.25,
    )
    pink_track = pink * pink_lfo

    # 3. White noise + slowest random-interval sine volume modulation (intervals x3)
    white = generate_white_noise(n_samples, rng)
    white_lfo = random_interval_lfo(
        n_samples=n_samples,
        sample_rate=sample_rate,
        min_interval_s=19.0,
        max_interval_s=29.0,
        min_freq_hz=0.02,
        max_freq_hz=0.15,
        rng=rng,
        floor=0.15,
    )
    white_track = (0.5 * white) * white_lfo

    # 4. Downmix all tracks to mono
    downmix = (brown_track + pink_track + white_track) / 3.0

    # 5. Master volume component: slow random-interval sine wave (intervals x3)
    master_lfo = random_interval_lfo(
        n_samples=n_samples,
        sample_rate=sample_rate,
        min_interval_s=7.5,
        max_interval_s=21.0,
        min_freq_hz=0.04,
        max_freq_hz=0.25,
        rng=rng,
        floor=0.2,
    )
    final_signal = downmix * master_lfo

    # Prevent clipping while preserving dynamics
    peak = np.max(np.abs(final_signal))
    if peak > 0.99:
        final_signal = final_signal * (0.99 / peak)

    return final_signal


def write_wav_mono_16bit(path: str, samples: np.ndarray, sample_rate: int) -> None:
    pcm = np.clip(samples * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm.tobytes())


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Downmix volume-modulated brown, pink, and white noise with a master LFO."
    )
    parser.add_argument(
        "-m",
        "--milliesconds",
        "--milliseconds",
        "--milleseconds",
        dest="milliseconds",
        type=float,
        required=True,
        help="Target duration in milliseconds.",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=str,
        default="output.wav",
        help="Output WAV file path (default: output.wav).",
    )
    parser.add_argument(
        "--sample-rate",
        type=int,
        default=24000,
        help="Sample rate in Hz (default: 24000).",
    )
    parser.add_argument(
        "--seed",
        type=int,
        default=None,
        help="Optional random seed (default: random seed).",
    )
    return parser.parse_args()


args = parse_args()
used_seed = args.seed if args.seed is not None else secrets.randbelow(2**31 - 1)
audio = render_mix(
    duration_ms=args.milliseconds,
    sample_rate=args.sample_rate,
    seed=used_seed,
)
write_wav_mono_16bit(args.output, audio, args.sample_rate)
print(
    f"Wrote {args.milliseconds} ms ({len(audio)} samples at {args.sample_rate} Hz, "
    f"seed={used_seed}) to {args.output}"
)