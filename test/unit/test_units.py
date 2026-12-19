# SPDX-License-Identifier: Apache-2.0
"""Per-module unit tests. Use these while you write each module yourself.

Run all:            cd test/unit && python -m pytest -v test_units.py
Run one module:     python -m pytest -v test_units.py -k crc15
"""

import os
import random
import sys
from pathlib import Path

import cocotb
import pytest
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge

HERE = Path(__file__).resolve().parent
SRC = HERE.parent.parent / "src"
sys.path.insert(0, str(HERE.parent))
from can_model import crc15, stuff  # noqa: E402


async def start(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await FallingEdge(dut.clk)


# ---------------------------------------------------------------- CRC-15
@cocotb.test()
async def crc15_matches_model(dut):
    await start(dut)
    rng = random.Random(1)
    for _ in range(50):
        bits = [rng.getrandbits(1) for _ in range(rng.randint(1, 100))]
        dut.clear.value = 1
        dut.enable.value = 0
        await FallingEdge(dut.clk)
        dut.clear.value = 0
        for b in bits:
            dut.enable.value = 1
            dut.bit_in.value = b
            await FallingEdge(dut.clk)
        dut.enable.value = 0
        assert int(dut.crc.value) == crc15(bits)
        # Feed the CRC itself: register must end at zero.
        c = crc15(bits)
        for i in range(14, -1, -1):
            dut.enable.value = 1
            dut.bit_in.value = (c >> i) & 1
            await FallingEdge(dut.clk)
        dut.enable.value = 0
        assert int(dut.crc.value) == 0


# ---------------------------------------------------------------- de-stuffer
@cocotb.test()
async def destuff_removes_stuff_bits(dut):
    await start(dut)
    rng = random.Random(2)
    dut.enable.value = 0
    dut.sample.value = 0
    for _ in range(20):
        data = [0] + [rng.choice([0, 0, 0, 1]) for _ in range(60)]   # SOF + runs
        line = stuff(data)
        got = []
        for i, b in enumerate(line):
            dut.enable.value = 0 if i == 0 else 1      # SOF arrives while idle
            dut.rx_bit.value = b
            dut.sample.value = 1
            await RisingEdge(dut.clk)
            assert int(dut.stuff_err.value) == 0
            if int(dut.bit_valid.value):
                got.append(b)
            await FallingEdge(dut.clk)
            dut.sample.value = 0
            await FallingEdge(dut.clk)
        assert got == data


@cocotb.test()
async def destuff_flags_six_equal_bits(dut):
    await start(dut)
    seen = False
    for i, b in enumerate([0] * 7):
        dut.enable.value = 0 if i == 0 else 1
        dut.rx_bit.value = b
        dut.sample.value = 1
        await RisingEdge(dut.clk)
        seen |= bool(int(dut.stuff_err.value))
        await FallingEdge(dut.clk)
    assert seen


# ---------------------------------------------------------------- FIFO
@cocotb.test()
async def fifo_order_and_overflow(dut):
    await start(dut)
    dut.push.value = 0
    dut.pop.value = 0
    assert int(dut.empty.value) == 1
    for v in (0xAAAA, 0x5555, 0x1234):       # third push overflows (DEPTH 2)
        dut.din.value = v
        dut.push.value = 1
        await RisingEdge(dut.clk)
        ovf = int(dut.overflow.value)
        await FallingEdge(dut.clk)
    dut.push.value = 0
    assert ovf == 1 and int(dut.full.value) == 1
    for v in (0xAAAA, 0x5555):
        assert int(dut.dout.value) == v
        dut.pop.value = 1
        await FallingEdge(dut.clk)
    dut.pop.value = 0
    assert int(dut.empty.value) == 1


# ---------------------------------------------------------------- runner
UNITS = {
    "can_crc15":   (["can_crc15.v"], "crc15_matches_model", {}),
    "can_destuff": (["can_destuff.v"], "destuff_removes_stuff_bits,destuff_flags_six_equal_bits", {}),
    "can_fifo":    (["can_fifo.v"], "fifo_order_and_overflow", {"WIDTH": 16}),
}


@pytest.mark.parametrize("top", list(UNITS))
def test_unit(top):
    from cocotb_tools.runner import get_runner

    files, tests, params = UNITS[top]
    src_dir = Path(os.environ.get("SRC_DIR", SRC))   # point at your own RTL
    runner = get_runner("icarus")
    runner.build(
        sources=[src_dir / f for f in files],
        hdl_toplevel=top,
        parameters=params,
        build_dir=HERE / "sim_build" / top,
        always=True,
        timescale=("1ns", "1ps"),
    )
    runner.test(
        hdl_toplevel=top,
        test_module="test_units",
        testcase=tests.split(","),
        test_dir=HERE,
        build_dir=HERE / "sim_build" / top,
    )
