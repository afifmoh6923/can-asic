# 04 — can_crc15 (CRC-15 LFSR)

**File to write:** `src/can_crc15.v`  
**Unit test:** `cd test/unit && python -m pytest -v test_units.py -k crc15`

## Interface
| Port | Dir | Width | Meaning |
|---|---|---|---|
| clk, rst_n | in | 1 | |
| clear | in | 1 | set CRC to 0 (held high while idle) |
| enable | in | 1 | shift in `bit_in` this clock |
| bit_in | in | 1 | de-stuffed bit |
| crc | out | 15 | current register value |

Constant: `POLY = 0x4599`

## Pseudocode
```
feedback = bit_in XOR crc[14]                  # combinational

on every rising clock edge:
    if reset OR clear:
        crc = 0
    else if enable:
        crc = (crc shifted left by 1, bit 0 = 0)
        if feedback: crc = crc XOR POLY
```

## Things to get right
- Keep only 15 bits after the shift (drop the old bit 14).
- Receiver trick: keep `enable` on through the 15 received CRC bits. A good frame leaves `crc == 0`.
- Check against the Python model: `from can_model import crc15`.
