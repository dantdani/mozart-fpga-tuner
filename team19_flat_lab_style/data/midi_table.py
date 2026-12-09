# Note table for freq_to_note_converter: MIDI 40 (E2) .. 76 (E5), Q16.16 Hz, one per line.

LOWEST = 40
HIGHEST = 88

with open("midi_freq_q16_16.mem", "w", encoding="utf-8") as outfile:
    for midi in range(LOWEST, HIGHEST + 1):
        freq = 440.0 * 2 ** ((midi - 69) / 12)
        outfile.write(format(round(freq * 65536), "08X") + "\n")
