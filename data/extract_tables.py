# one-time extraction of lookup tables from the original tuner_readout.sv
import re
from pathlib import Path

data = Path(__file__).resolve().parent
src = (data.parent / "hdl/dram/tuner_readout.sv").read_text()

# midi frequency table
entries = re.findall(r"7'd(\d+): base_centi_hz = 21'd(\d+)", src)

if entries:
    freq = [0] * 128
    for addr, val in entries:
        freq[int(addr)] = int(val)

    (data / "midi_freq.mem").write_text("\n".join(f"{v:06x}" for v in freq) + "\n")

# cents ratio table
entries = re.findall(r"8'd(\d+): cent_ratio = 17'd(\d+)", src)

if entries:
    ratio = [65536] * 201
    for addr, val in entries:
        ratio[int(addr)] = int(val)

    (data / "cent_ratio.mem").write_text("\n".join(f"{v:05x}" for v in ratio) + "\n")

# font table
entries = re.findall(r"16'h([0-9a-fA-F]+): font_row = 92'h([0-9a-fA-F]+)", src)

if entries:
    glyphs = sorted({int(addr, 16) >> 6 for addr, val in entries})
    glyph_ids = {g: i + 1 for i, g in enumerate(glyphs)}

    font = [0] * ((len(glyphs) + 1) * 64)
    mapping = [0] * 1024

    for g in glyphs:
        mapping[g] = glyph_ids[g]

    for addr, val in entries:
        addr = int(addr, 16)
        index = glyph_ids[addr >> 6] * 64 + (addr & 63)
        font[index] = int(val, 16)

    (data / "font.mem").write_text("\n".join(f"{v:023x}" for v in font) + "\n")
    (data / "font_map.mem").write_text("\n".join(f"{v:02x}" for v in mapping) + "\n")

    print("Font ROM depth:", len(font))