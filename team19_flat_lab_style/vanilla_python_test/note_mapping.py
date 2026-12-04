import numpy as np
import math
NOTE_NAMES = [
    "C", "C#", "D", "D#", "E", "F",
    "F#", "G", "G#", "A", "A#", "B"
]

def frequency_to_midi(
    frequency: float
) -> float:
    """
    Convert a frequency to a fractional MIDI note number.

    Args:
        frequency: Input frequency in Hz.

    Returns:
        Fractional MIDI note number.
    """
    if not math.isfinite(frequency) or frequency <= 0:
        raise ValueError("Frequency must be finite and positive.")

    return 69 + 12 * math.log2(frequency / 440.0)



def midi_to_note(
    midi_number: int
) -> str:
    """
    Convert a MIDI note number to a musical note name.

    Args:
        midi_number: Integer MIDI note number.

    Returns:
        Musical note name with octave, e.g. "A4".
    """
    if not isinstance(midi_number, int):
        raise TypeError("MIDI note number must be an integer.")

    note_name = NOTE_NAMES[midi_number % 12]
    octave = midi_number // 12 - 1

    return f"{note_name}{octave}"


def cents_deviation(
    frequency: float,
    reference_frequency: float
) -> float:
    """
    Calculate pitch deviation from a reference note.

    Args:
        frequency: Measured frequency in Hz.
        reference_frequency: Reference frequency in Hz.

    Returns:
        Signed pitch deviation in cents.
    """
    if frequency <= 0 or reference_frequency <= 0:
        raise ValueError("Frequencies must be positive.")

    return 1200 * math.log2(
        frequency / reference_frequency
    )


def detect_note(
    frequency: float
) -> tuple[str, float]:
    """
    Identify the nearest musical note and its tuning error.

    Args:
        frequency: Estimated fundamental frequency in Hz.

    Returns:
        note: Nearest musical note name.
        cents: Signed deviation from that note in cents.
    """
    fractional_midi = frequency_to_midi(frequency)

    # Round to nearest semitone
    nearest_midi = round(fractional_midi)

    # Convert MIDI number to note name
    note = midi_to_note(nearest_midi)

    # Calculate ideal frequency of the nearest note
    reference_frequency = 440.0 * (
        2 ** ((nearest_midi - 69) / 12)
    )

    cents = cents_deviation(
        frequency,
        reference_frequency
    )

    return note, cents


if __name__ == "__main__":

    from generate_audio import generate_sine
    from windowing import hann_window, apply_window
    from fft_reference import compute_fft
    from pitch_detection import estimate_frequency

    SAMPLE_RATE = 48000
    FRAME_SIZE = 4096
    SINE_FREQ = 440

    # Generate 440 Hz sine wave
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

    # Estimate frequency
    estimated_frequency = estimate_frequency(
        magnitudes,
        SAMPLE_RATE,
        FRAME_SIZE
    )

    # Map frequency to note
    note, cents = detect_note(estimated_frequency)

    print(f"Actual frequency: {SINE_FREQ:.4f} Hz")
    print(f"Estimated frequency: {estimated_frequency:.4f} Hz")
    print(f"Detected note: {note}")
    print(f"Cents deviation: {cents:+.2f}")