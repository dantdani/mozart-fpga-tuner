import numpy as np
import matplotlib.pyplot as plt


def compute_fft(
    samples: np.ndarray,
    sample_rate: int = 48000
) -> tuple[np.ndarray, np.ndarray]:
    """
    Compute the FFT of a real-valued audio frame.

    Args:
        samples: Input audio samples.
        sample_rate: Sampling frequency in Hz.

    Returns:
        frequencies: Frequency corresponding to each FFT bin.
        magnitudes: Magnitude of each FFT bin.
    """
    # Real-valued FFT: nonnegative frequencies only
    spectrum = np.fft.rfft(samples)

    # Magnitude of each complex FFT coefficient
    magnitudes = np.abs(spectrum)

    # Frequency associated with each bin
    frequencies = np.fft.rfftfreq(
        len(samples),
        d=1 / sample_rate
    )

    return frequencies, magnitudes


def find_peak_bin(
    magnitudes: np.ndarray
) -> int:
    """
    Find the FFT bin with the largest magnitude.

    Args:
        magnitudes: FFT magnitude spectrum.

    Returns:
        Index of the maximum-magnitude FFT bin.
    """
    if len(magnitudes) == 0:
        raise ValueError("Magnitude spectrum cannot be empty.")

    # Exclude DC when searching for an audio frequency
    peak_bin = np.argmax(magnitudes[1:]) + 1

    return int(peak_bin)


def plot_spectrum(
    frequencies: np.ndarray,
    magnitudes: np.ndarray
) -> None:
    """
    Plot the FFT magnitude spectrum.

    Args:
        frequencies: Frequency of each FFT bin.
        magnitudes: Magnitude of each FFT bin.

    Returns:
        None.
    """
    if len(frequencies) != len(magnitudes):
        raise ValueError(
            "Frequencies and magnitudes must have equal lengths."
        )

    plt.figure(figsize=(12, 5))

    plt.plot(frequencies, magnitudes)

    plt.title("FFT Magnitude Spectrum")
    plt.xlabel("Frequency (Hz)")
    plt.ylabel("Magnitude")

    # Focus on musical frequencies
    plt.xlim(0, 2000)

    plt.grid(True)
    plt.tight_layout()
    plt.show()


if __name__ == "__main__":

    from generate_audio import generate_sine
    from windowing import hann_window, apply_window

    SAMPLE_RATE = 48000
    FRAME_SIZE = 4096
    SINE_FREQ = 440

    # Generate one FFT frame
    samples = generate_sine(
        frequency=SINE_FREQ,
        sample_rate=SAMPLE_RATE,
        duration=FRAME_SIZE / SAMPLE_RATE,
        amplitude=0.8
    )

    # Apply Hann window
    window = hann_window(FRAME_SIZE)
    windowed_samples = apply_window(samples, window)

    # Compute FFT
    frequencies, magnitudes = compute_fft(
        windowed_samples,
        SAMPLE_RATE
    )

    # Find dominant frequency bin
    peak_bin = find_peak_bin(magnitudes)
    peak_frequency = frequencies[peak_bin]

    print(f"FFT size: {FRAME_SIZE}")
    print(f"Bin spacing: {SAMPLE_RATE / FRAME_SIZE:.6f} Hz")
    print(f"Peak bin: {peak_bin}")
    print(f"Peak frequency: {peak_frequency:.4f} Hz")
    print(f"Actual frequency: {SINE_FREQ} Hz")
    print(f"Frequency error: {abs(peak_frequency - SINE_FREQ):.4f} Hz")

    plot_spectrum(frequencies, magnitudes)