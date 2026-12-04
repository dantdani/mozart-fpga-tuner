import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge
import os
from pathlib import Path
from cocotb_tools.runner import get_runner


@cocotb.test()
async def test_fft_controller(dut):
    """Walk the controller through one butterfly: IDLE -> READ_BRAMS -> WAIT_FOR_BRAMS -> BUTTERFLY -> WRITE_BACK -> ADVANCE."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    # Initialize every input before reset and while reset is asserted.
    dut.rst.value = 1
    dut.start.value = 0
    dut.butterfly_done.value = 0

    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

    # Deassert at a falling edge, when inputs can be changed safely.
    await FallingEdge(dut.clk)
    dut.rst.value = 0

    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

    # Drive start on a falling edge, before the sampling rising edge.
    await FallingEdge(dut.clk)
    dut.start.value = 1

    # Rising edge 1: ...
    await RisingEdge(dut.clk)
    await ReadOnly()

    dut._log.info(f"state: {dut.state.value}, busy: {dut.busy.value}")
    dut._log.info(
        f"stage: {dut.stage_counter.value}, butterfly: {dut.butterfly_counter.value}"
    )
    dut._log.info(
        f"addr_a: {dut.addr_a.value}, addr_b: {dut.addr_b.value}, "
        f"twiddle_addr: {dut.twiddle_addr.value}"
    )

    #   test here!!


def fft_controller_runner():
    """Simulate the module using the Python runner."""
    sim = os.getenv("SIM", "icarus")

    # Gets the directory where this python script lives
    proj_path = Path(__file__).resolve().parent

    sources = [proj_path.parent / "fft_impl" / "fft_controller.sv"]
    hdl_toplevel = "fft_controller"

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
    fft_controller_runner()
