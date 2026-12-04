import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge
import os
from pathlib import Path
from cocotb_tools.runner import get_runner
import numpy as np

N = 4096
NUM_STAGES = 12
TOLERANCE = 16  # LSBs of error allowed vs numpy after the 1/4096 scaling

#reverse addressing-> Decimation in time!
def bit_reverse(n):
    return int(format(n, "012b")[::-1], 2)

#aggresively convert to int16
def to_int16(v):
    v = v & 0xFFFF
    return v - 0x10000 if v & 0x8000 else v


async def run_fft(dut, samples):
    """Preload samples into the working bram, run the fft, return 4096 complex results."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    # Initialize every input before reset and while reset is asserted.
    dut.rst.value = 1
    dut.start.value = 0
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

    #wait for 5 clock cycles for things to settle
    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

    # Deassert at a falling edge, when inputs can be changed safely.
    await FallingEdge(dut.clk)
    dut.rst.value = 0

    #wait for 5 clock cycles for things to settle(can be skipped)
    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

    await FallingEdge(dut.clk)

    # Load the twiddle rom straight from twiddle.mem.
    mem_path = Path(__file__).resolve().parent.parent / "data" / "twiddle.mem"
    with open(mem_path) as f:
        for i, line in enumerate(f):
            dut.TWIDDLE_ROM.twiddle_rom.BRAM[i].value = int(line.strip(), 16)

    # Load the input samples in bit reversed order: real in the top 16 bits, imaginary 0.
    for n in range(N):
        word = (int(samples[n]) & 0xFFFF) << 16
        dut.our_bram.fft_working_bram_inst.BRAM[bit_reverse(n)].value = word

    #at this insatance all the twdilles factors and 4096 data are ready in "memory"
    # Tell the engine a frame is ready and kick it off.
    dut.frame_ready.value = 1
    dut.start.value = 1

    # Wait for done.
    cycles = 0
    while True:
        await RisingEdge(dut.clk)
        await ReadOnly()
        cycles += 1
        if int(dut.done.value) == 1:
            break
        assert cycles < 400000, "fft never finished"

    dut._log.info(f"fft done after {cycles} cycles, stage counter = {dut.fft_stage.value}")

    await FallingEdge(dut.clk)
    dut.start.value = 0
    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

    # Read the results back out of the working bram. They are in natural order now.
    results = np.zeros(N, dtype=complex)
    for k in range(N):
        word = int(dut.our_bram.fft_working_bram_inst.BRAM[k].value)
        results[k] = complex(to_int16(word >> 16), to_int16(word & 0xFFFF))
    return results


def compare(dut, samples, results, name):
    expected = np.fft.fft(samples.astype(float)) / N
    err_re = np.abs(results.real - expected.real)
    err_im = np.abs(results.imag - expected.imag)
    worst = max(err_re.max(), err_im.max())
    worst_bin = int(np.argmax(np.maximum(err_re, err_im)))

    for k in (0, 1, 100, 700, 2048, 4095):
        dut._log.info(f"{name} bin {k}: hw = {results[k]}, numpy/4096 = {expected[k]:.2f}")
    dut._log.info(f"{name} worst error = {worst:.2f} LSB at bin {worst_bin}")

    bad = np.where((err_re > TOLERANCE) | (err_im > TOLERANCE))[0]
    for k in bad[:10]:
        dut._log.error(f"{name} bin {k}: hw = {results[k]}, expected = {expected[k]:.2f}")
    assert len(bad) == 0, f"{name}: {len(bad)} bins outside tolerance"


@cocotb.test()
async def test_fft_impulse(dut):
    """Impulse in: every bin should be the same real value."""
    samples = np.zeros(N, dtype=np.int16)
    #test on exactly one
    samples[0] = 16000
    results = await run_fft(dut, samples)
    compare(dut, samples, results, "impulse")


@cocotb.test()
async def test_fft_two_tones(dut):
    """Two sines at bins 100 and 700: peaks there and at the mirror bins, near zero elsewhere."""
    n = np.arange(N)
    samples = (10000 * np.sin(2 * np.pi * 100 * n / N)
               + 3000 * np.sin(2 * np.pi * 700 * n / N)).astype(np.int16)
    results = await run_fft(dut, samples)
    compare(dut, samples, results, "two tones")


@cocotb.test()
async def test_fft_random(dut):
    """Random int16 noise: no structure, just has to match numpy everywhere."""
    rng = np.random.default_rng(6205)
    samples = rng.integers(-4000, 4000, size=N).astype(np.int16)
    results = await run_fft(dut, samples)
    compare(dut, samples, results, "random")


def fft_impl_runner():
    """Simulate the module using the Python runner."""
    sim = os.getenv("SIM", "icarus")

    # Gets the directory where this python script lives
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
    fft_impl_runner()
