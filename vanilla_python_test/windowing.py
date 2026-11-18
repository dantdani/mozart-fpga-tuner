import numpy as np
import matplotlib.pyplot as plt

def hann_window(
    frame_size: int = 4096
) -> np.ndarray:
    """
    Generate a Hann window.

    Args:
        frame_size: Number of samples in the window.

    Returns:
        NumPy array of Hann window coefficients.
    """
    n = np.arange(frame_size)

    window = 0.5 * (
        1 - np.cos(2 * np.pi * n / (frame_size - 1))
    )

    return window

def apply_window(
    samples: np.ndarray,
    window: np.ndarray
) -> np.ndarray:
    """
    Apply a window to an audio frame.

    Args:
        samples: Input audio frame.
        window: Window coefficients.

    Returns:
        Windowed audio samples.
    """
    if len(samples) != len(window):
        raise ValueError(
            "Samples and window must have the same length."
        )

    return samples * window
    
if __name__ == "__main__":

    from generate_audio import generate_sine

    SAMPLE_RATE = 48000
    FRAME_SIZE = 4096

    # Generate exactly one FFT frame
    samples = generate_sine(
        frequency=440,
        sample_rate=SAMPLE_RATE,
        duration=FRAME_SIZE / SAMPLE_RATE
    )

    window = hann_window(FRAME_SIZE)
    windowed_samples = apply_window(samples, window)

    n = np.arange(FRAME_SIZE)

    plt.figure(figsize=(12, 5))

    plt.plot(n, samples, label="Original sine", alpha=0.5)
    plt.plot(n, windowed_samples, label="Windowed sine")

    plt.xlabel("Sample index (n)")
    plt.ylabel("Amplitude")
    plt.title("Hann Window Applied to 440 Hz Sine")
    plt.legend()
    plt.grid(True)
    plt.tight_layout()
    plt.show()
