# SPDX-License-Identifier: Apache-2.0
"""Top-level cocotb tests for the CAN capture chip (tt_um_can_capture)."""

import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

from can_model import CanFrame

CLK_PERIOD_PS = 62_500          # 16 MHz
SPI_HALF_NS = 375               # 1.33 MHz SCK (must be <= clk/8)

CMD_STATUS, CMD_READ_FRAME, CMD_WRITE_BRP, CMD_READ_BRP = 0x01, 0x02, 0x03, 0x04


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------
async def reset(dut):
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_PS, unit="ps").start())
    dut.ena.value = 1
    dut.uio_in.value = 0
    dut.can_rx.value = 1
    dut.spi_sck.value = 0
    dut.spi_cs_n.value = 1
    dut.spi_mosi.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 10)


async def drive_bits(dut, bits, bitrate=250_000, ppm=0, jitter_ps=0):
    """Put a list of bus bits on can_rx at the given bit rate.

    ppm: transmitter clock error in parts per million (+ = slower).
    jitter_ps: random edge jitter, to mimic a real transceiver.
    """
    bit_ps = int(1e12 / bitrate * (1 + ppm / 1e6))
    for b in bits:
        dut.can_rx.value = b
        j = random.randint(-jitter_ps, jitter_ps) if jitter_ps else 0
        await Timer(bit_ps + j, unit="ps")


async def idle_bus(dut, n_bits=11, bitrate=250_000):
    await drive_bits(dut, [1] * n_bits, bitrate)


async def spi_xfer(dut, tx):
    """Full-duplex SPI mode 0 transfer. Returns the bytes read on MISO."""
    rx = []
    dut.spi_cs_n.value = 0
    await Timer(SPI_HALF_NS, unit="ns")
    for byte in tx:
        val = 0
        for i in range(7, -1, -1):
            dut.spi_mosi.value = (byte >> i) & 1
            await Timer(SPI_HALF_NS, unit="ns")
            dut.spi_sck.value = 1
            val = (val << 1) | int(dut.spi_miso.value)
            await Timer(SPI_HALF_NS, unit="ns")
            dut.spi_sck.value = 0
        rx.append(val)
    await Timer(SPI_HALF_NS, unit="ns")
    dut.spi_cs_n.value = 1
    await Timer(4 * SPI_HALF_NS, unit="ns")
    return bytes(rx)


async def read_status(dut):
    r = await spi_xfer(dut, [CMD_STATUS, 0x00])
    return r[1]


async def read_frame(dut):
    assert int(dut.irq.value) == 1, "no frame waiting (IRQ low): the chip did not accept the frame"
    r = await spi_xfer(dut, [CMD_READ_FRAME] + [0] * 16)
    return r[1:]


def check_record(dut, got, frame):
    exp = frame.expected_record()
    got_masked = got[:5] + b"\x00\x00\x00" + got[8:]   # ignore timestamp
    dut._log.info(f"got  {got.hex(' ')}")
    assert got_masked == exp, f"record mismatch\n got {got_masked.hex(' ')}\n exp {exp.hex(' ')}"
    return int.from_bytes(got[5:8], "big")


async def send_frame(dut, frame, **kw):
    await drive_bits(dut, frame.bus_bits(), **kw)


# Status byte: {overflow, crc_err, stuff_or_form_err, bus_active, fifo_full, count[2:0]}
ST_OVERFLOW, ST_CRC, ST_ERR, ST_BUSY, ST_FULL = 0x80, 0x40, 0x20, 0x10, 0x08


def fifo_count(status):
    return status & 0x7


# --------------------------------------------------------------------------
# Tests
# --------------------------------------------------------------------------
@cocotb.test()
async def test_standard_frame(dut):
    """11-bit ID, 8 data bytes."""
    await reset(dut)
    await idle_bus(dut)
    f = CanFrame(0x123, data=bytes([0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x02, 0x03, 0x04]))
    await send_frame(dut, f)
    assert int(dut.irq.value) == 1, "IRQ should be high with a frame waiting"
    st = await read_status(dut)
    assert fifo_count(st) == 1, f"status {st:#04x}"
    check_record(dut, await read_frame(dut), f)
    assert int(dut.irq.value) == 0, "IRQ should drop after the frame is popped"


@cocotb.test()
async def test_extended_j1939_frame(dut):
    """29-bit ISOBUS/J1939 style ID."""
    await reset(dut)
    await idle_bus(dut)
    f = CanFrame(0x18FEF100, ext=True, data=bytes([0xFF, 0xFF, 0x7D, 0x00, 0x00, 0xFF, 0xFF, 0xFF]))
    await send_frame(dut, f)
    check_record(dut, await read_frame(dut), f)


@cocotb.test()
async def test_short_and_remote_frames(dut):
    """DLC 0, DLC 3, remote frame, and DLC > 8 (treated as 8 bytes)."""
    await reset(dut)
    await idle_bus(dut)
    frames = [
        CanFrame(0x7FF, data=b""),
        CanFrame(0x000, data=b"\x11\x22\x33"),
        CanFrame(0x0CF00400, ext=True, rtr=True, dlc=8),
        CanFrame(0x555, data=bytes(range(8)), dlc=15),
    ]
    for f in frames:
        await send_frame(dut, f)
        check_record(dut, await read_frame(dut), f)


@cocotb.test()
async def test_timestamps(dut):
    """Timestamp is captured at SOF and counts microseconds at 16 MHz."""
    await reset(dut)
    await idle_bus(dut)
    f = CanFrame(0x100, data=b"\x01")
    gap_bits = 200
    await send_frame(dut, f)
    await idle_bus(dut, gap_bits)
    await send_frame(dut, f)
    t1 = check_record(dut, await read_frame(dut), f)
    t2 = check_record(dut, await read_frame(dut), f)
    expected_us = (len(f.bus_bits()) + gap_bits) * 4      # 4 us per bit
    dut._log.info(f"t1={t1} t2={t2} delta={t2 - t1} us, expected {expected_us}")
    assert abs((t2 - t1) - expected_us) <= 2


@cocotb.test()
async def test_fifo_overflow(dut):
    """Three frames into a 2-deep FIFO: third is dropped, overflow flag set."""
    await reset(dut)
    await idle_bus(dut)
    frames = [CanFrame(0x10 + i, data=bytes([i])) for i in range(3)]
    for f in frames:
        await send_frame(dut, f)
    st = await read_status(dut)
    assert st & ST_OVERFLOW, f"overflow flag not set, status {st:#04x}"
    assert st & ST_FULL, "fifo_full not set"
    assert fifo_count(st) == 2
    st = await read_status(dut)
    assert not (st & ST_OVERFLOW), "STATUS read should clear the overflow flag"
    check_record(dut, await read_frame(dut), frames[0])
    check_record(dut, await read_frame(dut), frames[1])
    assert fifo_count(await read_status(dut)) == 0


@cocotb.test()
async def test_crc_error_rejected(dut):
    """A frame with a wrong CRC is not stored; the CRC flag is set."""
    await reset(dut)
    await idle_bus(dut)
    bad = CanFrame(0x321, data=b"\xAA\x55\xAA\x55")
    await drive_bits(dut, bad.bus_bits(corrupt_bit=30))
    st = await read_status(dut)
    assert st & ST_CRC, f"CRC flag not set, status {st:#04x}"
    assert fifo_count(st) == 0
    # The chip must recover and take the next good frame.
    good = CanFrame(0x322, data=b"\x01\x02")
    await send_frame(dut, good)
    check_record(dut, await read_frame(dut), good)


@cocotb.test()
async def test_error_frame_recovery(dut):
    """Another node aborts a frame with an error flag; we discard and recover."""
    await reset(dut)
    await idle_bus(dut)
    f = CanFrame(0x18EAFF00, ext=True, data=b"\x00\xEE\x00")
    partial = f.bus_bits()[:25]
    error_frame = [0] * 6 + [1] * 8 + [1] * 3     # flag + delimiter + intermission
    await drive_bits(dut, partial + error_frame)
    st = await read_status(dut)
    assert st & ST_ERR, f"stuff/form error flag not set, status {st:#04x}"
    assert fifo_count(st) == 0
    await send_frame(dut, f)   # retransmission
    check_record(dut, await read_frame(dut), f)


@cocotb.test()
async def test_form_error_eof(dut):
    """A dominant bit inside EOF is a form error."""
    await reset(dut)
    await idle_bus(dut)
    f = CanFrame(0x42, data=b"\x42")
    bits = f.bus_bits()
    bits[-10 + 2] = 0      # 3rd EOF bit dominant
    await drive_bits(dut, bits + [1] * 11)
    st = await read_status(dut)
    assert st & ST_ERR and fifo_count(st) == 0, f"status {st:#04x}"


@cocotb.test()
async def test_brp_write_500k(dut):
    """Reprogram the prescaler over SPI and receive at 500 kbit/s."""
    await reset(dut)
    r = await spi_xfer(dut, [CMD_READ_BRP, 0])
    assert r[1] == 3, f"default BRP {r[1]}"
    await spi_xfer(dut, [CMD_WRITE_BRP, 1])        # 16e6 / (16 * 2) = 500k
    r = await spi_xfer(dut, [CMD_READ_BRP, 0])
    assert r[1] == 1
    await idle_bus(dut, bitrate=500_000)
    f = CanFrame(0x1ABCDE01, ext=True, data=b"\xCA\xFE")
    await send_frame(dut, f, bitrate=500_000)
    check_record(dut, await read_frame(dut), f)


@cocotb.test()
async def test_random_frames_clock_tolerance(dut):
    """Random frames from a transmitter whose clock is off by up to +/-0.3 %."""
    await reset(dut)
    await idle_bus(dut)
    rng = random.Random(1234)
    random.seed(99)
    for n in range(25):
        ext = rng.random() < 0.7
        can_id = rng.getrandbits(29 if ext else 11)
        rtr = rng.random() < 0.1
        dlc = rng.randint(0, 8)
        data = bytes(rng.getrandbits(8) for _ in range(dlc))
        f = CanFrame(can_id, ext=ext, data=data, rtr=rtr, dlc=dlc)
        ppm = rng.randint(-3000, 3000)
        await send_frame(dut, f, ppm=ppm, jitter_ps=40_000)
        got = await read_frame(dut)
        check_record(dut, got, f)
    st = await read_status(dut)
    assert (st & 0xE0) == 0, f"unexpected error flags {st:#04x}"
