# Mozart: a real-time FPGA guitar tuner

Mozart listens to a guitar through a digital microphone, works out which note is being played and how far out of tune it is, and shows the result on a 720p HDMI dial. All signal processing and video runs in SystemVerilog on a Xilinx Spartan-7 (XC7S50), with no processor involved.

Final project for MIT 6.205 (Digital Systems Laboratory), Fall 2026, by Dandi Desta, Nathan ([nnt-git13](https://github.com/nnt-git13)) and Firaol Lemu ([firaollemu](https://github.com/firaollemu)).

![Mozart dial face](hdl/dram/mozart_static_background.png)

*The dial face stored in DDR3. The needle, note names and microphone level are drawn over it live.*

## At a glance

| | |
| --- | --- |
| Range | E2 to E6 (MIDI 40 to 88) |
| Sampling | 48 kHz, 16-bit, from an I2S microphone |
| FFT | 4096-point, radix-2, in-place, 16-bit fixed point |
| FFT time | 245,760 cycles (2.46 ms at 100 MHz) |
| FFT accuracy | Within 2.5 LSB of NumPy on random input (simulation) |
| Bin width | 11.7 Hz, refined by interpolating between bins |
| Display | 1280x720 HDMI, plus seven-segment note and cents readout |
| Board | Urbana, Spartan-7 XC7S50 |

## How it works

```mermaid
flowchart LR
    MIC[I2S microphone] --> FE[Audio front end<br/>DC removal, PCM16]
    FE --> BUF[4096-sample<br/>circular buffer]
    BUF --> WIN[Hann window]
    WIN --> FFT[4096-point FFT]
    FFT --> MAG[Power spectrum]
    MAG --> PITCH[Harmonic scoring]
    PITCH --> INT[Peak interpolation]
    INT --> NOTE[Note and cents]
    NOTE --> SM[Smoothing]
    SM --> UI[HDMI dial and<br/>seven-segment]
    DDR[(DDR3 background)] --> UI
```

1. **Capture.** The front end drives the microphone clocks, removes DC offset and keeps the latest 4096 samples (85 ms) in a circular buffer.
2. **Transform.** Samples are windowed and written to block RAM in bit-reversed order. One pipelined radix-2 butterfly then works through all 12 stages in place, using Q2.14 twiddle factors.
3. **Find the pitch.** The loudest bin is often a harmonic rather than the note itself. Each candidate between about 70 Hz and 1.35 kHz is scored on its first eight harmonics, using a search window that widens with harmonic number. Candidates that are weak at their own frequency are rejected, and quiet frames report no note.
4. **Refine it.** An FFT bin is wider than the gap between low guitar notes, so a parabola is fitted to the log power of the peak and its two neighbors to estimate the frequency between bins.
5. **Name it.** The frequency is matched to the nearest note, the error is converted to cents, and a note must be detected three times before the display switches to it.
6. **Draw it.** The dial background streams from DDR3 while the needle, computed with CORDIC, and the text are overlaid in the pixel clock domain. Pitch results cross clock domains through a handshake.

## Who built what

| | |
| --- | --- |
| **Dandi Desta** | FFT engine: butterfly, controller, working memory, twiddle generation and test benches. Pitch-detection tuning: eight-harmonic scoring, silence gate and log-power interpolation |
| **Nathan** | Audio front end, HDMI and DDR3 display path, user interface, top-level integration and timing closure |
| **Firaol Lemu** | Hann window, power spectrum, first pitch detector, note and cents conversion, smoothing and CORDIC needle |

## Controls

| Control | Function |
| --- | --- |
| `BTN0` | Reset |
| `SW5` to `SW0` | Target note, as semitones above E2 |
| `SW6` | Arm a take; switching it off freezes the reading |
| `BTN1` | Start a take |
| `SW14` | Demo mode: shows a fixed test note without a microphone |

## Repository layout

| Path | Contents |
| --- | --- |
| `hdl/fft_impl/` | FFT, windowing, pitch detection, note conversion |
| `hdl/frontend/` | I2S receiver and audio conditioning |
| `hdl/brams/` | Audio, FFT, twiddle, window and spectrum memories |
| `hdl/hdmi/`, `hdl/dram/` | Video, CORDIC needle, user interface, DDR3 frame buffer |
| `data/` | Lookup tables and the Python scripts that generate them |
| `vanilla_python_test/` | Python prototype of the pitch detector, with guitar recordings |
| `team19_flat_lab_style/` | Earlier single-folder version, with working simulation scripts |

## Simulate

Needs [Icarus Verilog](https://steveicarus.github.io/iverilog/) 12, Python 3, and `pip install cocotb numpy pytest`. Run the tests from the single-folder version, which has the same FFT source files:

```bash
cd team19_flat_lab_style/sim
python3 test_fft_impl.py         # impulse, two-tone and random input, compared with NumPy
python3 test_fft_drain.py        # windowed tone through to the power spectrum
python3 test_audio_frontend.py   # I2S timing and sample capture
```

## Build

With Vivado installed, run from the repository root:

```bash
vivado -mode batch -source build.tcl
```

This writes the bitstream to `obj/final.bit`, with timing and utilization reports alongside it.

## Acknowledgements

Parts of the video, DDR3 and clocking code come from the 6.205 labs, and the memory controller is based on the open-source [UberDDR3](https://github.com/AngeloJacobo/UberDDR3).
