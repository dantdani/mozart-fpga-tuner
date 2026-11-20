import cocotb
from cocotb.clock import Clock
from cocotb.triggers import Timer, ClockCycles
import os
import sys
from pathlib import Path
from cocotb_tools.runner import get_runner


@cocotb.test()
async def test_radix_2(dut):
    """ Let's test the Radix_2 module!  """
    # Create a clock on port clk with a period of 10 ns
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start()) 

    #hold reset 
    dut.rst.value = 1
    # wait for 5 clock cycles
    await ClockCycles(dut.clk, 5) 
    #releae reset
    dut.rst.value = 0
    # wait for 5 more clock cycles
    await ClockCycles(dut.clk, 5)

    # log data 
    dut._log.info("statrting test")
    # set the inputs TO KNOW VALUES 16 BITS AND check the intermediary values over the next 3 clkc ccycles
    dut.in_valid.value = 1
    dut.first_operand_real.value = 0x1234
    dut.first_operand_imaginary.value = 0x5678
    dut.second_operand_real.value = 0x9ABC
    dut.second_operand_imaginary.value = 0xDEF0

    #choose twiddle factor
    dut.twiddle_factor_real.value = 0x1111
    dut.twiddle_factor_imaginary.value = 0x2222

    #wait for 1 clk cycle to let the inputs propagate
    await ClockCycles(dut.clk, 1)
    dut.in_valid.value = 0
    dut._log.info(f"fisyt cycle in_valid is {dut.pipelined_valid[0].value}")
    dut._log.info(f"First cycle the piplined data are {dut.pipelined_first_operand_real[0].value} and {dut.pipelined_first_operand_imaginary[0].value}")
    dut._log.info(f"temp_real_firsy is {dut.temp_real_first.value} and temp_imaginary_first is {dut.temp_imaginary_first.value}")
    dut._log.info(f"temp_real_second is {dut.temp_real_second.value} and temp_imaginary_second is {dut.temp_imaginary_second.value}")

    #wait one clock cycle to let the data propagate to the next stage
    await ClockCycles(dut.clk, 1)

    dut._log.info(f"Second cycle the piplined data are {dut.pipelined_first_operand_real[1].value} and {dut.pipelined_first_operand_imaginary[1].value}")
    dut._log.info(f"in_valid on second cycle is {dut.pipelined_valid[1].value}")

    #finally wait for 1 more clock cycle to let the data propagate to the output stage
    await ClockCycles(dut.clk, 1)

    dut._log.info(f"Ouputs are {dut.first_result_real.value} and {dut.first_result_imaginary.value} and {dut.second_result_real.value} and {dut.second_result_imaginary.value}")
    dut._log.info(f"out_valid is {dut.out_valid.value}")

    #check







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
    sources = [proj_path.parent / "../" / "hdl" / "fft_impl" / "radix_2_butterfly.sv"]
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