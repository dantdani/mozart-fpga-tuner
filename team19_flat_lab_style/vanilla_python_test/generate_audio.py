import numpy as np
import matplotlib.pyplot as plt


def generate_sine(
    frequency: float,
    sample_rate: int = 48000,
    duration: float = 1.0,
    amplitude: float = 0.8
) -> np.ndarray:
    """
    Generate a pure sinusoidal audio signal.

    Args:
        frequency: Frequency of the sine wave in Hz.
        sample_rate: Audio sampling frequency in Hz.
        duration: Signal duration in seconds.
        amplitude: Peak amplitude of the waveform.

    Returns:
        NumPy array containing the generated audio samples.
    """

    num_samples = int(sample_rate * duration)

    # Discrete sampling timestamps
    t = np.arange(num_samples) / sample_rate

    # x[n] = A * sin(2*pi*f*n/fs)
    samples = amplitude * np.sin(
        2 * np.pi * frequency * t
    )

    return samples


def plot_waveform(
    samples: np.ndarray,
    sample_rate: int
) -> None:
    """
    Plot an audio signal in the time domain.

    Args:
        samples: Audio sample array.
        sample_rate: Sampling frequency in Hz.

    Returns:
        None.
    """
    if sample_rate <= 0:
        raise ValueError("Sample rate must be positive.")

    t = np.arange(len(samples)) / sample_rate

    plt.figure(figsize=(12, 4))
    plt.stem(t, samples)

    plt.title("Discrete-Time Audio Waveform")
    plt.xlabel("Time (seconds)")
    plt.ylabel("Amplitude")

    plt.grid(True)
    plt.tight_layout()
    plt.show()


if __name__ == "__main__":

    SAMPLE_RATE = 48000
    FREQUENCY = 440
    DURATION = 1.0
    AMPLITUDE = 0.8

    samples = generate_sine(
        frequency=FREQUENCY,
        sample_rate=SAMPLE_RATE,
        duration=DURATION,
        amplitude=AMPLITUDE
    )

    print(f"Number of samples: {len(samples)}")
    print(f"Sampling rate: {SAMPLE_RATE} Hz")
    print(f"Signal frequency: {FREQUENCY} Hz")
    print(f"Maximum amplitude: {np.max(samples):.6f}")
    print(f"Minimum amplitude: {np.min(samples):.6f}")

    # Plot the first 10 ms so individual cycles are visible
    display_samples = int(0.0020 * SAMPLE_RATE)

    plot_waveform(
        samples[:display_samples],
        SAMPLE_RATE
    )
