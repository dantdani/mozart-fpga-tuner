import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge
import os
from pathlib import Path
from cocotb_tools.runner import get_runner
import numpy as np

N = 4096
FS = 48000
TONES_HZ = [164.81, 170.0, 261.63, 440.0, 445.31, 659.26]   # E3, E3/F3 gap, C4, A4, bin 38 exact, E5
PEAK_TOL = 0.15          # relative error on peak bin
FLOOR_RATIO = 0.01       # leakage limit, |k - peak| > 5


def to_int16(v):
    v = v & 0xFFFF
    return v - 0x10000 if v & 0x8000 else v


def load_mem(path):
    with open(path) as f:
        return [int(line.strip(), 16) for line in f if line.strip()]


async def run_frame(dut, samples, hann):
    """Stream one frame, wait for spectrum_ready, read bins 0..2047."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    dut.rst.value = 1
    dut.start.value = 1
    dut.sample_in_a.value = 0
    dut.sample_in_b.value = 0
    dut.coeff_in_a.value = 0
    dut.coeff_in_b.value = 0
    dut.frame_start.value = 0
    dut.sample_valid.value = 0
    dut.coeff_valid.value = 0
    dut.read_en.value = 0
    dut.spectrum_read_en.value = 0
    dut.spectrum_read_addr.value = 0

    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()
    await FallingEdge(dut.clk)

    # Load twiddle ROM.
    mem_path = Path(__file__).resolve().parent.parent / "data" / "twiddle.mem"
    for i, word in enumerate(load_mem(mem_path)):
        dut.TWIDDLE_ROM.twiddle_rom.BRAM[i].value = word

    # frame_start pulse.
    dut.frame_start.value = 1
    await FallingEdge(dut.clk)
    dut.frame_start.value = 0
    await FallingEdge(dut.clk)

    # 2048 pairs, one valid cycle each.
    for i in range(N // 2):
        dut.sample_in_a.value = int(samples[2 * i]) & 0xFFFF
        dut.sample_in_b.value = int(samples[2 * i + 1]) & 0xFFFF
        dut.coeff_in_a.value = hann[2 * i]
        dut.coeff_in_b.value = hann[2 * i + 1]
        dut.sample_valid.value = 1
        dut.coeff_valid.value = 1
        dut.read_en.value = 1
        await FallingEdge(dut.clk)
        dut.sample_valid.value = 0
        dut.coeff_valid.value = 0
        dut.read_en.value = 0
        await FallingEdge(dut.clk)

    # Wait for spectrum_ready.
    cycles = 0
    while True:
        await RisingEdge(dut.clk)
        await ReadOnly()
        cycles += 1
        if int(dut.spectrum_ready.value) == 1:
            break
        assert cycles < 400000, "spectrum_ready never came"
    dut._log.info(f"spectrum_ready after {cycles} cycles")

    max_power = int(dut.spectrum_max_power.value)

    # Read spectrum.
    await FallingEdge(dut.clk)
    power = np.zeros(N // 2, dtype=np.int64)
    for k in range(N // 2):
        dut.spectrum_read_addr.value = k
        dut.spectrum_read_en.value = 1
        await RisingEdge(dut.clk)
        await ReadOnly()
        assert int(dut.spectrum_read_valid.value) == 1, f"no read_valid for bin {k}"
        power[k] = int(dut.spectrum_power_out.value)
        await FallingEdge(dut.clk)
    dut.spectrum_read_en.value = 0

    return power, max_power


def expected_power(samples, hann):
    windowed = samples.astype(float) * (np.array(hann, dtype=float) / 65536.0)
    spectrum = np.fft.fft(windowed) / N
    re = np.round(spectrum.real)
    im = np.round(spectrum.imag)
    return (re * re + im * im)[: N // 2]


@cocotb.test()
async def test_drain_tone_sweep(dut):
    """Hann windowed sinusoids. Expected peak bin = numpy peak bin for each tone."""
    hann_path = Path(__file__).resolve().parent.parent / "data" / "hann_coeffs.mem"
    hann = load_mem(hann_path)
    assert len(hann) == N, f"hann_coeffs.mem has {len(hann)} lines, expected {N}"

    n = np.arange(N)
    for tone in TONES_HZ:
        samples = (10000 * np.sin(2 * np.pi * tone * n / FS)).astype(np.int16)

        power, max_power = await run_frame(dut, samples, hann)
        expected = expected_power(samples, hann)

        hw_peak = int(np.argmax(power[1:])) + 1
        ref_peak = int(np.argmax(expected[1:])) + 1

        dut._log.info(f"{tone} Hz: hw peak bin {hw_peak}, numpy peak bin {ref_peak}, "
                      f"power {power[hw_peak]} vs {expected[hw_peak]:.0f}, max_power {max_power}")

        assert hw_peak == ref_peak, f"{tone} Hz: peak at bin {hw_peak}, expected {ref_peak}"
        assert max_power == power[1:].max(), f"{tone} Hz: spectrum_max_power mismatch"

        rel = abs(power[hw_peak] - expected[hw_peak]) / expected[hw_peak]
        assert rel < PEAK_TOL, f"{tone} Hz: peak power off by {rel*100:.1f}%"

        far = np.r_[1:hw_peak - 5, hw_peak + 6:N // 2]
        leak = power[far].max()
        assert leak < FLOOR_RATIO * power[hw_peak], f"{tone} Hz: leakage {leak} vs peak {power[hw_peak]}"

def fft_drain_runner():
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent

    sources = [
        proj_path.parent / "hdl" / "fft_impl.sv",
        proj_path.parent / "hdl" / "fft_controller.sv",
        proj_path.parent / "hdl" / "radix_2_butterfly.sv",
        proj_path.parent / "hdl" / "windowing.sv",
        proj_path.parent / "hdl" / "spectrum_magnitude.sv",
        proj_path.parent / "hdl" / "fft_working_bram.sv",
        proj_path.parent / "hdl" / "twiddle_factor_bram.sv",
        proj_path.parent / "hdl" / "sprectrum_bram.sv",
        proj_path.parent / "hdl" / "xilinx_single_port_ram_read_first.sv",
        proj_path.parent / "hdl" / "xilinx_true_dual_port_read_first_2_clock_ram.sv",
    ]
    hdl_toplevel = "fft_impl"

    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel=hdl_toplevel,
        always=True,
        timescale=('1ns', '1ps'),
        waves=True
    )
    test_file = os.path.basename(__file__).replace(".py", "")
    runner.test(
        hdl_toplevel=hdl_toplevel,
        test_module=test_file,
        waves=True
    )


if __name__ == "__main__":
    fft_drain_runner()