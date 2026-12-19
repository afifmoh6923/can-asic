# SPDX-License-Identifier: Apache-2.0
"""Pure-Python CAN 2.0 frame model used by the testbench.

Builds the exact bit sequence a transmitter would put on the bus,
including CRC-15 and bit stuffing. No simulator needed, so you can play
with it in a normal Python shell:

    >>> from can_model import CanFrame
    >>> f = CanFrame(0x18FEF100, ext=True, data=bytes(8))
    >>> f.bus_bits()[:20]
"""

from dataclasses import dataclass, field

CRC15_POLY = 0x4599


def to_bits(value, width):
    """MSB-first list of bits."""
    return [(value >> (width - 1 - i)) & 1 for i in range(width)]


def crc15(bits):
    crc = 0
    for b in bits:
        fb = b ^ ((crc >> 14) & 1)
        crc = (crc << 1) & 0x7FFF
        if fb:
            crc ^= CRC15_POLY
    return crc


def stuff(bits):
    """Insert a complement bit after every 5 equal bits."""
    out, run, last = [], 0, None
    for b in bits:
        out.append(b)
        if b == last:
            run += 1
        else:
            run, last = 1, b
        if run == 5:
            out.append(1 - b)
            run, last = 1, 1 - b
    return out


@dataclass
class CanFrame:
    can_id: int
    ext: bool = False
    data: bytes = b""
    rtr: bool = False
    dlc: int = None           # defaults to len(data)
    ack: bool = True          # some other node ACKs (dominant ACK slot)

    def __post_init__(self):
        if self.dlc is None:
            self.dlc = len(self.data)

    def n_bytes(self):
        return 0 if self.rtr else min(self.dlc, 8)

    def unstuffed_bits(self):
        """SOF .. end of data field (the part covered by the CRC)."""
        b = [0]  # SOF
        if self.ext:
            b += to_bits(self.can_id >> 18, 11)
            b += [1, 1]                         # SRR, IDE
            b += to_bits(self.can_id & 0x3FFFF, 18)
            b += [int(self.rtr), 0, 0]          # RTR, r1, r0
        else:
            b += to_bits(self.can_id, 11)
            b += [int(self.rtr), 0, 0]          # RTR, IDE, r0
        b += to_bits(self.dlc, 4)
        for byte in self.data[: self.n_bytes()]:
            b += to_bits(byte, 8)
        return b

    def bus_bits(self, corrupt_bit=None):
        """Full frame as seen on the bus, with stuffing.

        corrupt_bit: index into the unstuffed bits to flip AFTER the CRC is
        computed. Produces a frame with legal stuffing but a bad CRC.
        """
        bits = self.unstuffed_bits()
        bits = bits + to_bits(crc15(bits), 15)
        if corrupt_bit is not None:
            bits[corrupt_bit] ^= 1
        bits = stuff(bits)
        bits += [1]                              # CRC delimiter
        bits += [0 if self.ack else 1]           # ACK slot
        bits += [1]                              # ACK delimiter
        bits += [1] * 7                          # EOF
        bits += [1] * 3                          # intermission
        return bits

    def expected_record(self, ts=0):
        """16-byte record the chip should return over SPI (timestamp masked)."""
        rec = bytearray(16)
        rec[0] = (int(self.ext) << 7) | (int(self.rtr) << 6) | (self.dlc & 0xF)
        rec[1:5] = self.can_id.to_bytes(4, "big")
        rec[5:8] = (ts & 0xFFFFFF).to_bytes(3, "big")
        for i, byte in enumerate(self.data[: self.n_bytes()]):
            rec[8 + i] = byte
        return bytes(rec)
