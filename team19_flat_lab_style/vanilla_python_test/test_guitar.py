
import numpy as np
from pathlib import Path
from math import gcd

from scipy.io import wavfile
from scipy.signal import resample_poly

from windowing import hann_window, apply_window
from fft_reference import compute_fft, plot_spectrum
from pitch_detection import estimate_frequency, frequency_error
from note_mapping import detect_note


def load_audio(
    file_path: str | Path,
    target_sample_rate: int = 48000
) -> tuple[np.ndarray, int]:
    """
    Load and preprocess a WAV audio recording.

    Args:
        file_path: Path to the audio recording.
        target_sample_rate: Desired sampling frequency in Hz.

    Returns:
        samples: Mono, floating-point audio samples.
        sample_rate: Sampling rate after conversion.
    """

    file_path = Path(file_path)

    if not file_path.exists():
        raise FileNotFoundError(file_path)

    if target_sample_rate <= 0:
        raise ValueError("Target sample rate must be positive.")

    sample_rate, samples = wavfile.read(file_path)

    # Convert integer PCM to normalized floating point
    if np.issubdtype(samples.dtype, np.integer):
        info = np.iinfo(samples.dtype)

        if np.issubdtype(samples.dtype, np.unsignedinteger):
            midpoint = (info.max + 1) / 2
            samples = (samples.astype(np.float64) - midpoint) / midpoint
        else:
            scale = max(abs(int(info.min)), int(info.max))
            samples = samples.astype(np.float64) / scale
    else:
        samples = samples.astype(np.float64)

    # Convert stereo or multichannel audio to mono
    if samples.ndim == 2:
        samples = np.mean(samples, axis=1)

    if samples.ndim != 1:
        raise ValueError("Expected mono or multichannel WAV audio.")

    # Resample if necessary
    if sample_rate != target_sample_rate:
        factor = gcd(sample_rate, target_sample_rate)

        up = target_sample_rate // factor
        down = sample_rate // factor

        samples = resample_poly(samples, up, down)
        sample_rate = target_sample_rate

    return samples, sample_rate


def extract_frame(
    samples: np.ndarray,
    start_index: int,
    frame_size: int = 4096
) -> np.ndarray:
    """
    Extract one fixed-length audio frame.

    Args:
        samples: Full audio recording.
        start_index: Starting sample index.
        frame_size: Number of samples to extract.

    Returns:
        NumPy array of frame_size consecutive samples.
    """

    if start_index < 0 or frame_size <= 0:
        raise ValueError("Invalid start index or frame size.")

    end_index = start_index + frame_size

    if end_index > len(samples):
        raise ValueError("Audio recording is too short for this frame.")

    return samples[start_index:end_index]


def analyze_guitar(
    file_path: str | Path,
    frame_size: int = 4096
) -> tuple[float, str, float]:
    """
    Run the complete FFT-based pitch detection pipeline.

    Args:
        file_path: Path to the guitar WAV recording.
        frame_size: Number of samples per FFT frame.

    Returns:
        frequency: Estimated dominant frequency in Hz.
        note: Nearest musical note.
        cents: Signed deviation from the nearest note.
    """

    samples, sample_rate = load_audio(file_path)

    # Skip the initial picking transient
    start_index = int(0.10 * sample_rate)

    frame = extract_frame(
        samples,
        start_index,
        frame_size
    )

    window = hann_window(frame_size)
    windowed = apply_window(frame, window)

    frequencies, magnitudes = compute_fft(
        windowed,
        sample_rate
    )

    estimated_frequency = estimate_frequency(
        magnitudes,
        sample_rate,
        frame_size
    )

    note, cents = detect_note(estimated_frequency)

    print(f"File: {Path(file_path).name}")
    print(f"Estimated frequency: {estimated_frequency:.4f} Hz")
    print(f"Detected note: {note}")
    print(f"Cents deviation: {cents:+.2f}")

    plot_spectrum(frequencies, magnitudes)

    return estimated_frequency, note, cents


def test_known_note(
    file_path: str | Path,
    expected_frequency: float
) -> float:
    """
    Evaluate pitch estimation error for a known guitar note.

    Args:
        file_path: Path to a recording of a known note.
        expected_frequency: Ground-truth frequency in Hz.

    Returns:
        Absolute frequency error in Hz.
    """

    estimated_frequency, note, cents = analyze_guitar(file_path)

    error = frequency_error(
        estimated_frequency,
        expected_frequency
    )

    print(f"Expected frequency: {expected_frequency:.4f} Hz")
    print(f"Absolute error: {error:.4f} Hz")

    return error


if __name__ == "__main__":

    AUDIO_DIR = Path(__file__).resolve().parent / "audio_samples"

    AUDIO_FILE = AUDIO_DIR / "Guitar.mf.sulE.E2B2.mono.wav"

    test_known_note(
        file_path=AUDIO_FILE,
        expected_frequency=82.41
    )