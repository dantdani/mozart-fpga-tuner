import cocotb
import os
import sys
from pathlib import Path
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge, FallingEdge, ReadOnly
from cocotb_tools.runner import get_runner


test_file = os.path.basename(__file__).replace(".py", "")


@cocotb.test()
async def test_a(dut):
  """ Test two-port hann windowing"""

  dut._log.info("Starting windowing test...")

  cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())

  # Initalize values
  dut.rst.value = 1
  dut.frame_start.value = 0
  dut.read_en.value = 0
  dut.sample_valid.value = 0
  dut.coeff_valid.value = 0
  
  dut.sample_in_a.value = 0
  dut.sample_in_b.value = 0
  dut.coeff_in_a.value = 0
  dut.coeff_in_b.value = 0
  
  await ClockCycles(dut.clk, 3)
  await ReadOnly()
  
  assert int(dut.coeff_addr_a.value) == 0
  assert int(dut.coeff_addr_b.value) == 1
  assert int(dut.out_valid.value) == 0

  # Done with reset
  await FallingEdge(dut.clk)
  dut.rst.value = 0
  dut.frame_start.value = 1

  await RisingEdge(dut.clk)
  await ReadOnly()

  assert int(dut.coeff_addr_a.value) == 0
  assert int(dut.coeff_addr_b.value) == 1


  # get samples
  await FallingEdge(dut.clk)
  dut.frame_start.value = 0
  dut.read_en.value = 1
  dut.sample_valid.value = 1
  dut.coeff_valid.value = 1

  dut.sample_in_a.value = 8
  dut.sample_in_b.value = (-8) & 0xFFFF


  # random hann coeff vals - represetns 0.5
  dut.coeff_in_a.value = 32768
  dut.coeff_in_b.value = 32768


  # check correct vals are stored
  await RisingEdge(dut.clk)
  await ReadOnly()

  assert int(dut.coeff_addr_a.value) == 2
  assert int(dut.coeff_addr_b.value) == 3
  assert int(dut.out_valid.value) == 0

  await FallingEdge(dut.clk)
  dut.read_en.value = 0
  dut.sample_valid.value = 0
  dut.coeff_valid.value = 0


  # do multiplication

  await RisingEdge(dut.clk)
  await ReadOnly()

  assert int(dut.out_valid.value) == 0

  # trim output to 16-bit

  await RisingEdge(dut.clk)
  await ReadOnly()

  assert int(dut.out_valid.value) == 1

  assert dut.sample_out_a.value.to_signed() == 4, \
    "incorrect mult for sample a"

  assert dut.sample_out_b.value.to_signed() == -4, \
    "incorrect mult for sample b"

  dut._log.info("multiplication passed.")

  await RisingEdge(dut.clk)
  await ReadOnly()

  assert int(dut.out_valid.value) == 0

  dut._log.info("everything worked!")


def windowing_runner():
    """Windowing Tester."""

    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")

    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))

    sources = [
        proj_path / "hdl" / "fft_impl" / "windowing.sv"
    ]

    build_test_args = ["-Wall"]
    parameters = {}

    sys.path.append(str(proj_path / "sim"))

    hdl_toplevel = "windowing"
    runner = get_runner(sim)

    runner.build(
        sources=sources,
        hdl_toplevel=hdl_toplevel,
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale=('1ns', '1ps'),
        waves=True
    )

    runner.test(
        hdl_toplevel=hdl_toplevel,
        test_module=test_file,
        test_args=[],
        waves=True
    )


if __name__ == "__main__":
    windowing_runner()


  
