# 10 — project.v (Tiny Tapeout top level)

**File to write:** `src/project.v` (module `tt_um_can_capture`)

## Pins
| Pin | Signal |
|---|---|
| ui_in[0] | CAN RX (from SN65HVD230 R pin) |
| ui_in[1] | SPI SCK |
| ui_in[2] | SPI CS_N |
| ui_in[3] | SPI MOSI |
| uo_out[0] | SPI MISO |
| uo_out[1] | IRQ (frame waiting) |
| uo_out[2] | bus_active |
| uo_out[3] | toggles at each sample point (debug) |
| uo_out[4] | synchronized RX (debug) |
| uo_out[5] | CRC error flag |
| uo_out[6] | stuff/form error flag |
| uo_out[7] | FIFO overflow flag |
| uio[7:0] | unused: uio_oe = 0, uio_out = 0 |

## Wiring (pseudocode)
```
can_rx   = sync(ui_in[0], reset 1)
spi_sck  = sync(ui_in[1], reset 0)
spi_cs_n = sync(ui_in[2], reset 1)
spi_mosi = sync(ui_in[3], reset 0)

timing   : brp, can_rx, hard_sync_en        -> sample, rx_bit
destuff  : stuff_en, sample, rx_bit         -> bit_valid, stuff_err
crc      : crc_clear, crc_en, rx_bit        -> crc
ts       :                                  -> ts_now
fsm      : sample, rx_bit, bit_valid, stuff_err, crc, ts_now
             -> hard_sync_en, stuff_en, crc_en, crc_clear, bus_active,
                frame_valid, record, err_stuff, err_form, err_crc
fifo     : push = frame_valid, din = record, pop -> dout, empty, full, count, overflow
spi      : spi pins, tx_byte                 -> miso, rx_valid, rx_byte
host_if  : cs_n, rx_valid, rx_byte, dout, empty, full, count, bus_active,
           overflow, err_crc, err_stuff|err_form
             -> tx_byte, pop, brp, flags

sample_toggle flips on every sample pulse
drive uo_out as in the pin table; uio_out = 0; uio_oe = 0
mark unused inputs: _unused = AND of {ena, ui_in[7:4], uio_in}
```

Notice the loops: the FSM tells the timing block when to hard-sync, tells the de-stuffer when stuffing applies, and tells the CRC when to run. Those are the control signals that tie the chip together.
