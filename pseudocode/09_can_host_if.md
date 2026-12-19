# 09 — can_host_if (SPI command decoder)

**File to write:** `src/can_host_if.v`  
**Tested by:** `test_fifo_overflow`, `test_brp_write_500k` and every read.

## Commands
| Byte | Name | Reply bytes | Side effect at CS rise |
|---|---|---|---|
| 0x01 | STATUS | status, repeated | clears sticky flags |
| 0x02 | READ_FRAME | 16-byte record | pops FIFO if ≥ 1 reply byte read |
| 0x03 | WRITE_BRP | (next MOSI byte → brp) | |
| 0x04 | READ_BRP | brp | |

During the command byte itself, MISO always carries STATUS.

Status = `{overflow, crc_err, stuff_or_form_err, bus_active, fifo_full, fifo_count[2:0]}`

## Registers
`cmd`(8) `byte_idx`(5) `cs_q`(1) `pop` `brp`(8, reset = DEFAULT_BRP) `flag_overflow` `flag_crc` `flag_err`

## Combinational
```
status   = {flag_overflow, flag_crc, flag_err, bus_active, fifo_full, fifo_count}
cs_rise  = cs_n AND NOT cs_q
frame_ix = byte_idx - 1

tx_byte =
    status                          if byte_idx == 0
    status                          if cmd == STATUS
    frame byte number frame_ix      if cmd == READ_FRAME and byte_idx <= 16
                                    (byte k = frame[127 - 8k -: 8])
    brp                             if cmd == READ_BRP
    0                               otherwise
```

## Pseudocode
```
on every rising clock edge:
    if reset: ...; brp = DEFAULT_BRP; stop
    cs_q = cs_n; pop = 0
    if ev_overflow: flag_overflow = 1        # same for ev_crc, ev_err

    if cs_rise:                                   # end of transaction
        if cmd == READ_FRAME and byte_idx >= 2 and fifo not empty: pop = 1
        if cmd == STATUS and byte_idx >= 1:
            flags = this clock's events (clears them unless one just arrived)
        cmd = 0; byte_idx = 0
    elif cs_n:
        byte_idx = 0
    elif rx_valid:
        if byte_idx == 0:                       cmd = rx_byte
        elif cmd == WRITE_BRP and byte_idx == 1: brp = rx_byte
        if byte_idx != 31: byte_idx++
```
