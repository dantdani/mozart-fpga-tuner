import cocotb
import os
import sys
import math
from pathlib import Path
from collections import deque

from cocotb.clock import Clock
from cocotb.triggers import (
    ClockCycles,
    RisingEdge,
    FallingEdge,
    ReadOnly,
    Timer,
    with_timeout,
)
from cocotb.utils import get_sim_time
from cocotb_tools.runner import get_runner


test_file = os.path.basename(__file__).replace(".py", "")

CLK_FREQ_HZ = 100_000_000
SAMPLE_RATE_HZ = 48_000
SINE_FREQ_HZ = 440

AMPLITUDE = 90_000
NUM_SAMPLES = 96
BUFFER_DEPTH = 8192


# ============================================================
# Python Reference Model
# ============================================================

def sine_sample(n):
    """Generate signed 24-bit SPH0645 PCM."""

    phase = (
        2 * math.pi * SINE_FREQ_HZ * n / SAMPLE_RATE_HZ
        + 0.23
    )

    pcm18 = round(AMPLITUDE * math.sin(phase))

    return pcm18 << 6


def signed_24(value):
    """Interpret 24-bit PCM as signed."""

    value &= 0xFFFFFF

    if value & 0x800000:
        value -= 1 << 24

    return value


def signed_16(value):
    """Interpret 16-bit PCM as signed."""

    value &= 0xFFFF

    if value & 0x8000:
        value -= 1 << 16

    return value


def pcm24_to_pcm16(sample):
    """Reference PCM conversion: bits [23:8]."""

    return signed_16(sample >> 8)


# ============================================================
# Reset Helper
# ============================================================

async def reset_dut(dut):
    """Initialize and reset the audio frontend."""

    dut.clk.value = 0
    dut.rst_n.value = 0

    dut.mic_sd.value = 0
    dut.rd_en.value = 0
    dut.rd_addr.value = 0

    cocotb.start_soon(
        Clock(dut.clk, 10, unit="ns").start()
    )

    await ClockCycles(dut.clk, 5)

    await FallingEdge(dut.clk)
    dut.rst_n.value = 1


# ============================================================
# Simulated SPH0645 Microphone
# ============================================================

async def drive_microphone(dut, expected):
    """
    Drive a left-channel SPH0645-style I2S stream.

    Args:
        dut: Audio frontend under test.
        expected: Queue of generated PCM24 samples.

    Returns:
        None.
    """

    previous_ws = int(dut.mic_ws.value)

    slot_bit = 0
    sample_index = 0
    current_sample = 0

    while True:

        await RisingEdge(dut.mic_sck)

        # Simulated clock-to-data propagation delay
        await Timer(1, unit="ns")

        ws = int(dut.mic_ws.value)

        if ws != previous_ws:
            previous_ws = ws
            slot_bit = 0

            if ws == 0:
                current_sample = sine_sample(sample_index)
                expected.append(current_sample)
                sample_index += 1
        else:
            slot_bit += 1

        # WS low: left channel selected
        # Position 0: I2S delay
        # Positions 1..24: PCM bits 23..0

        if ws == 0 and 1 <= slot_bit <= 24:

            bit_index = 24 - slot_bit

            raw = current_sample & 0xFFFFFF

            dut.mic_sd.value = (raw >> bit_index) & 1

        else:
            dut.mic_sd.value = 0


# ============================================================
# Check Receiver PCM24
# ============================================================

async def check_receiver(dut, expected):
    """Verify all reconstructed I2S samples."""

    for n in range(NUM_SAMPLES):

        await RisingEdge(
            dut.u_i2s_rx.sample_valid
        )
        await ReadOnly()

        assert expected, (
            "Receiver produced unexpected sample_valid"
        )

        reference = expected.popleft()

        actual = signed_24(
            int(dut.u_i2s_rx.sample.value)
        )

        dut._log.info(
            f"PCM24 [{n}]: "
            f"expected={reference}, actual={actual}"
        )

        assert actual == reference, (
            f"PCM24 mismatch at sample {n}: "
            f"expected={reference}, actual={actual}"
        )

        # Verify one-cycle valid strobe
        await RisingEdge(dut.clk)
        await ReadOnly()

        assert int(
            dut.u_i2s_rx.sample_valid.value
        ) == 0, (
            f"sample_valid remained high at sample {n}"
        )


# ============================================================
# Check Circular BRAM
# ============================================================

async def check_bram(dut):
    """
    Read stored PCM16 samples from circular BRAM.

    Compare against the Python PCM conversion reference.
    """

    # Allow PCM converter and BRAM write pipelines to drain.
    await ClockCycles(dut.clk, 4)
    await ReadOnly()

    assert int(dut.wr_ptr.value) == NUM_SAMPLES, (
        f"Wrong write pointer: "
        f"expected={NUM_SAMPLES}, "
        f"actual={int(dut.wr_ptr.value)}"
    )

    assert int(dut.buffer_full.value) == 0, (
        "Buffer should not be full after 96 samples"
    )

    for addr in range(NUM_SAMPLES):

        expected_pcm24 = sine_sample(addr)

        expected_pcm16 = pcm24_to_pcm16(
            expected_pcm24
        )

        # Apply read request away from rising edge
        await FallingEdge(dut.clk)

        dut.rd_en.value = 1
        dut.rd_addr.value = addr

        # LOW_LATENCY BRAM: synchronous read
        await RisingEdge(dut.clk)
        await ReadOnly()

        assert int(dut.rd_valid.value) == 1, (
            f"rd_valid missing at address {addr}"
        )

        actual_pcm16 = signed_16(
            int(dut.rd_data.value)
        )

        dut._log.info(
            f"BRAM [{addr}]: "
            f"expected={expected_pcm16}, "
            f"actual={actual_pcm16}"
        )

        assert actual_pcm16 == expected_pcm16, (
            f"BRAM mismatch at address {addr}: "
            f"expected={expected_pcm16}, "
            f"actual={actual_pcm16}"
        )

    await FallingEdge(dut.clk)
    dut.rd_en.value = 0

    await RisingEdge(dut.clk)
    await ReadOnly()

    assert int(dut.rd_valid.value) == 0, (
        "rd_valid did not deassert"
    )

    dut._log.info(
        "PASS: All PCM16 samples stored correctly in BRAM"
    )


# ============================================================
# Test 1: Complete Audio Frontend
# ============================================================

@cocotb.test()
async def test_audio_frontend_sine(dut):
    """Test microphone -> receiver -> PCM -> BRAM."""

    dut._log.info(
        "Starting complete audio frontend test"
    )

    await reset_dut(dut)

    expected = deque()

    mic_task = cocotb.start_soon(
        drive_microphone(dut, expected)
    )

    await with_timeout(
        check_receiver(dut, expected),
        10,
        "ms"
    )

    dut._log.info("PCM24 receiver verification passed")

    await check_bram(dut)

    mic_task.cancel()

    dut._log.info(
        "Complete audio frontend test passed!"
    )


# ============================================================
# Test 2: I2S Clock Timing
# ============================================================

@cocotb.test()
async def test_i2s_timing(dut):
    """Verify microphone SCK and WS timing."""

    dut._log.info("Starting I2S timing test")

    await reset_dut(dut)

    expected_bclk = SAMPLE_RATE_HZ * 64

    await RisingEdge(dut.mic_sck)

    start_ns = float(
        get_sim_time(unit="ns")
    )

    for _ in range(256):
        await RisingEdge(dut.mic_sck)

    end_ns = float(
        get_sim_time(unit="ns")
    )

    elapsed = (end_ns - start_ns) * 1e-9

    measured_bclk = 256 / elapsed

    dut._log.info(
        f"Expected SCK: {expected_bclk:.2f} Hz"
    )
    dut._log.info(
        f"Measured SCK: {measured_bclk:.2f} Hz"
    )

    assert abs(
        measured_bclk - expected_bclk
    ) / expected_bclk < 0.001, (
        "SCK frequency outside 0.1% tolerance"
    )

    # One high WS slot must contain 32 SCK periods.
    await RisingEdge(dut.mic_ws)

    for bit in range(32):
        await RisingEdge(dut.mic_sck)
        await ReadOnly()

        assert int(dut.mic_ws.value) == 1, (
            f"WS went low early at bit {bit}"
        )

    await with_timeout(
        FallingEdge(dut.mic_ws),
        1,
        "ms"
    )

    dut._log.info(
        "PASS: SCK frequency and WS framing"
    )


# ============================================================
# Cocotb Runner
# ============================================================

def audio_frontend_runner():
    """Complete frontend simulation runner."""

    sim = os.getenv("SIM", "icarus")

    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim"))

    # Find source files anywhere within hdl/.
    # Allows frontend/ and fft_impl/ subdirectories.
    def find_source(module_name):
        matches = []

        for ext in (".sv", ".v"):
            matches.extend(
                (proj_path / "hdl").rglob(
                    module_name + ext
                )
            )

        if len(matches) != 1:
            raise FileNotFoundError(
                f"Expected exactly one source for "
                f"{module_name}, found {matches}"
            )

        return matches[0]

    modules = [
        "audio_frontend",
        "i2s_rx",
        "i2s_slot_ctrl",
        "sd_input_capture",
        "i2s_shift_24",
        "i2s_sample_latch",
        "pcm_converter",
        "audio_circular_bram",
        "xilinx_true_dual_port_read_first_2_clock_ram",
    ]

    sources = [
        find_source(name) for name in modules
    ]

    hdl_toplevel = "audio_frontend"

    runner = get_runner(sim)

    runner.build(
        sources=sources,
        hdl_toplevel=hdl_toplevel,
        always=True,
        build_args=["-Wall"],
        timescale=("1ns", "1ps"),
        waves=True
    )

    runner.test(
        hdl_toplevel=hdl_toplevel,
        test_module=test_file,
        waves=True
    )


if __name__ == "__main__":
    audio_frontend_runner()