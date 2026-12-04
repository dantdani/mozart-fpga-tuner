import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge
import os
from pathlib import Path
from cocotb_tools.runner import get_runner


@cocotb.test()
async def test_spectrum_magnitude(dut):
    """Test one bin through the single-stage power pipeline."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    # Initialize every input before reset and while reset is asserted.
    dut.rst.value = 1
    dut.fft_data_valid.value = 0
    dut.fft_output_real.value = 0
    dut.fft_output_imaginary.value = 0
    dut.fft_freq_bin_index.value = 0

    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

    # Deassert at a falling edge, when inputs can be changed safely.
    await FallingEdge(dut.clk)
    dut.rst.value = 0

    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

    # Drive the transaction on a falling edge, before the sampling rising edge.
    await FallingEdge(dut.clk)
    dut.fft_data_valid.value = 1
    dut.fft_output_real.value = 0
    dut.fft_output_imaginary.value = 0
    dut.fft_freq_bin_index.value = 0

    # Rising edge 1: output register settles.
    await RisingEdge(dut.clk)
    await ReadOnly()

    dut._log.info(
        f"squared: {dut.squared_real.value}, {dut.squared_imaginary.value}"
    )
    dut._log.info(
        f"power: {dut.power_freq_bin.value}, bin: {dut.corresponding_bin_index.value}, "
        f"out_valid: {dut.out_valid.value}"
    )


def spectrum_magnitude_runner():
    """Simulate the module using the Python runner."""
    sim = os.getenv("SIM", "icarus")

    # Gets the directory where this python script lives
    proj_path = Path(__file__).resolve().parent

    sources = [proj_path.parent / "fft_impl" / "spectrum_magnitude.sv"]
    hdl_toplevel = "spectrum_magnitude"

    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel=hdl_toplevel,
        always=True,
        timescale=('1ns', '1ps')
    )

    test_file = os.path.basename(__file__).replace(".py", "")

    runner.test(
        hdl_toplevel=hdl_toplevel,
        test_module=test_file
    )

if __name__ == "__main__":
    spectrum_magnitude_runner()
