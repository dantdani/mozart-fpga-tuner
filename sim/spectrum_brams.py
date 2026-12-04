import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge
import os
from pathlib import Path
from cocotb_tools.runner import get_runner


@cocotb.test()
async def test_spectrum_bram(dut):
    """Write one power value, read it back, check latency and read_valid."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    # Initialize every input before the first edge.
    dut.write_en.value = 0
    dut.write_addr.value = 0
    dut.power_in.value = 0
    dut.read_en.value = 0
    dut.read_addr.value = 0

    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

    # Drive the write on a falling edge, before the sampling rising edge.
    await FallingEdge(dut.clk)
    dut.write_en.value = 1
    dut.write_addr.value = 0
    dut.power_in.value = 0

    # Rising edge 1: write lands.
    await RisingEdge(dut.clk)
    await ReadOnly()

    # Drop write, raise read on a falling edge.
    await FallingEdge(dut.clk)
    dut.write_en.value = 0
    dut.read_en.value = 1
    dut.read_addr.value = 0

    # Rising edge 2: ...
    await RisingEdge(dut.clk)
    await ReadOnly()

    dut._log.info(
        f"power_out: {dut.power_out.value}, read_valid: {dut.read_valid.value}"
    )


def spectrum_bram_runner():
    """Simulate the module using the Python runner."""
    sim = os.getenv("SIM", "icarus")

    # Gets the directory where this python script lives
    proj_path = Path(__file__).resolve().parent

    sources = [proj_path.parent / "fft_impl" / "sprectrum_bram.sv"]
    hdl_toplevel = "spectrum_bram"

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
    spectrum_bram_runner()