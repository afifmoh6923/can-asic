# 08 — spi_slave (SPI mode 0, byte level)

**File to write:** `src/spi_slave.v`  
**Tested by:** every SPI read in `test/test.py`.

## Interface
| Port | Dir | Width | Meaning |
|---|---|---|---|
| clk, rst_n | in | 1 | |
| sck, cs_n, mosi | in | 1 | already synchronized |
| miso | out | 1 | |
| rx_valid | out | 1 | pulse: rx_byte is new |
| rx_byte | out | 8 | |
| tx_byte | in | 8 | next byte to send (from host_if) |

## Registers
`sck_d`, `cs_d` (edge detectors), `bit_cnt`(3), `rx_shift`(7), `tx_shift`(8), `rx_valid`, `rx_byte`

## Combinational
```
sck_rise = sck_d == 0 AND sck == 1
sck_fall = sck_d == 1 AND sck == 0
cs_fall  = cs_d  == 1 AND cs_n == 0
miso     = 0 if cs_n else tx_shift[7]
```

## Pseudocode
```
on every rising clock edge:
    if reset: clear all (cs_d = 1); stop
    sck_d = sck; cs_d = cs_n; rx_valid = 0

    if cs_n:                 bit_cnt = 0
    elif cs_fall:            bit_cnt = 0; tx_shift = tx_byte
    elif sck_rise:
        rx_shift = rx_shift << 1 | mosi
        bit_cnt  = bit_cnt + 1                   # wraps 7 -> 0
        if bit_cnt == 7:
            rx_byte  = {rx_shift, mosi}
            rx_valid = 1
    elif sck_fall:
        if bit_cnt == 0: tx_shift = tx_byte      # a byte just finished
        else:            tx_shift = tx_shift << 1
```

## Things to get right
- Mode 0: the first MISO bit must be ready *before* the first rising edge, so load at CS fall.
- Because we oversample, SCK must be ≤ clk/8 (2 MHz at 16 MHz).
