import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge
import os
from pathlib import Path
from cocotb_tools.runner import get_runner


@cocotb.test()
async def test_radix_2(dut):
    """Test one transaction through the three-stage Radix-2 pipeline."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

    # Initialize every input before reset and while reset is asserted.
    dut.rst.value = 1
    dut.in_valid.value = 0
    dut.first_operand_real.value = 0
    dut.first_operand_imaginary.value = 0
    dut.second_operand_real.value = 0
    dut.second_operand_imaginary.value = 0
    dut.twiddle_factor_real.value = 0
    dut.twiddle_factor_imaginary.value = 0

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
    dut.in_valid.value = 1
    dut.first_operand_real.value = 0x1234
    dut.first_operand_imaginary.value = 0x5678
    dut.second_operand_real.value = -25924
    dut.second_operand_imaginary.value = -8464
    dut.twiddle_factor_real.value = 0x1111
    dut.twiddle_factor_imaginary.value = 0x2222

    # Rising edge 1: stage 0 and products settle.
    await RisingEdge(dut.clk)
    await ReadOnly()

    dut._log.info(f"Stage 1 valid: {dut.pipelined_valid[0].value}")
    dut._log.info(
        f"Stage 1 operands: {dut.pipelined_first_real_operand[0].value} "
        f"and {dut.pipelined_first_imaginary_operand[0].value}"
    )
    dut._log.info(
        f"temp_first: {dut.temp_real_first.value}, {dut.temp_ima_first.value}; "
        f"temp_second: {dut.temp_real_second.value}, {dut.temp_ima_second.value}"
    )

    assert int(dut.pipelined_valid[0].value) == 1
    assert int(dut.pipelined_valid[1].value) == 0
    assert int(dut.out_valid.value) == 0

    # Change valid on a falling edge so it cannot race the next rising edge.
    await FallingEdge(dut.clk)
    dut.in_valid.value = 0

    # Rising edge 2: stage 1 settles.
    await RisingEdge(dut.clk)
    await ReadOnly()

    dut._log.info(f"Stage 2 valid: {dut.pipelined_valid[1].value}")
    dut._log.info(
        f"Stage 2 operands: {dut.pipelined_first_real_operand[1].value} "
        f"and {dut.pipelined_first_imaginary_operand[1].value}"
    )

    assert int(dut.pipelined_valid[0].value) == 0
    assert int(dut.pipelined_valid[1].value) == 1
    assert int(dut.out_valid.value) == 0

    # Rising edge 3: output stage settles.
    await RisingEdge(dut.clk)
    await ReadOnly()

    dut._log.info(
        f"Outputs: {dut.first_result_real.value}, {dut.first_result_imaginary.value}, "
        f"{dut.second_result_real.value}, {dut.second_result_imaginary.value}"
    )
    dut._log.info(f"out_valid: {dut.out_valid.value}")

    assert int(dut.pipelined_valid[0].value) == 0
    assert int(dut.pipelined_valid[1].value) == 0
    assert int(dut.out_valid.value) == 1







def radix_2_runner():
    """Simulate the module using the Python runner."""
    sim = os.getenv("SIM", "icarus")

    # Gets the directory where this python script lives
    proj_path = Path(__file__).resolve().parent

    # 1. Tells it where your Verilog file is! 
    # (If your .sv file is in a folder called 'hdl', change this to proj_path.parent / "hdl" / "uart_transmit.sv")

    # proj_path is 'sim'. 
    # .parent goes up to 'lab03'. 
    # / "hdl" goes down into the hdl folder!
    sources = [proj_path.parent / "fft_impl" / "radix_2_butterfly.sv"]
    # 2. The exact name of your Verilog module
    hdl_toplevel = "radix_2_butterfly" 

    runner = get_runner(sim)
    # 3. Compile the Verilog
    runner.build(
        sources=sources,
        hdl_toplevel=hdl_toplevel,
        always=True,
        timescale=('1ns', '1ps')  # <--- ADD THIS LINE
    )

    # 4. Run the python test
    # Get the name of this python file (e.g., if you named it test_uart.py, this gets "test_uart")
    test_file = os.path.basename(__file__).replace(".py", "")

    runner.test(
        hdl_toplevel=hdl_toplevel,
        test_module=test_file
    )

if __name__ == "__main__":
    radix_2_runner()