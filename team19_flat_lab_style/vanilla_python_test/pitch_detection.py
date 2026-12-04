import numpy as np
from fft_reference import find_peak_bin

def parabolic_interpolation(
    magnitudes: np.ndarray,
    peak_bin: int
) -> float:
    """
    Refine an FFT peak location using parabolic interpolation.

    Args:
        magnitudes: FFT magnitude spectrum.
        peak_bin: Index of the maximum-magnitude bin.

    Returns:
        Estimated fractional FFT bin index.
    """
    if peak_bin <= 0 or peak_bin >= len(magnitudes) - 1:
        return float(peak_bin)

    # Three neighboring FFT magnitudes
    alpha = magnitudes[peak_bin - 1]
    beta  = magnitudes[peak_bin]
    gamma = magnitudes[peak_bin + 1]

    denominator = alpha - 2 * beta + gamma

    if abs(denominator) < 1e-12:
        return float(peak_bin)

    # Fractional offset from the center bin
    delta = 0.5 * (alpha - gamma) / denominator

    return float(peak_bin + delta)


def estimate_frequency(
    magnitudes: np.ndarray,
    sample_rate: int = 48000,
    fft_size: int = 4096
) -> float:
    """
    Estimate the dominant frequency of an audio frame.

    Args:
        magnitudes: FFT magnitude spectrum.
        sample_rate: Audio sampling frequency in Hz.
        fft_size: Number of samples used for the FFT.

    Returns:
        Estimated frequency in Hz.
    """
    if sample_rate <= 0 or fft_size <= 0:
        raise ValueError("Sample rate and FFT size must be positive.")

    if len(magnitudes) != fft_size // 2 + 1:
        raise ValueError("Magnitude spectrum does not match FFT size.")

    peak_bin = find_peak_bin(magnitudes)

    refined_bin = parabolic_interpolation(
        magnitudes,
        peak_bin
    )

    frequency = refined_bin * sample_rate / fft_size

    return float(frequency)


def frequency_error(
    estimated: float,
    expected: float
) -> float:
    """
    Calculate absolute frequency estimation error.

    Args:
        estimated: Detected frequency in Hz.
        expected: Ground-truth frequency in Hz.

    Returns:
        Absolute frequency error in Hz.
    """
    return abs(estimated - expected)


if __name__ == "__main__":

    from generate_audio import generate_sine
    from windowing import hann_window, apply_window
    from fft_reference import compute_fft

    SAMPLE_RATE = 48000
    FRAME_SIZE = 4096
    SINE_FREQ = 440

    # Generate reference sine
    samples = generate_sine(
        frequency=SINE_FREQ,
        sample_rate=SAMPLE_RATE,
        duration=FRAME_SIZE / SAMPLE_RATE
    )

    # Apply Hann window
    window = hann_window(FRAME_SIZE)
    windowed = apply_window(samples, window)

    # Compute FFT
    frequencies, magnitudes = compute_fft(
        windowed,
        SAMPLE_RATE
    )

    # Original FFT-bin estimate
    peak_bin = find_peak_bin(magnitudes)
    raw_frequency = frequencies[peak_bin]

    # Interpolated estimate
    refined_frequency = estimate_frequency(
        magnitudes,
        SAMPLE_RATE,
        FRAME_SIZE
    )

    print(f"Actual frequency: {SINE_FREQ:.4f} Hz")
    print(f"Peak bin: {peak_bin}")
    print(f"Raw FFT frequency: {raw_frequency:.4f} Hz")
    print(f"Interpolated frequency: {refined_frequency:.4f} Hz")
    print(f"Raw error: {frequency_error(raw_frequency, SINE_FREQ):.4f} Hz")
    print(f"Interpolated error: {frequency_error(refined_frequency, SINE_FREQ):.4f} Hz")
