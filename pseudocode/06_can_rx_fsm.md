# 06 — can_rx_fsm (frame decoder state machine)

**File to write:** `src/can_rx_fsm.v`  
**Tested by:** all of `test/test.py`.

This is the biggest module. Write it after 02–05 work.

## Interface
| Port | Dir | Width | Meaning |
|---|---|---|---|
| clk, rst_n | in | 1 | |
| sample, rx_bit | in | 1 | from bit timing |
| bit_valid, stuff_err | in | 1 | from de-stuffer |
| crc | in | 15 | from CRC |
| ts_now | in | 24 | from timestamp |
| hard_sync_en | out | 1 | state == IDLE |
| stuff_en | out | 1 | ID_A ≤ state ≤ CRC_DEL |
| crc_en | out | 1 | bit_valid AND ID_A ≤ state ≤ CRC |
| crc_clear | out | 1 | state == IDLE |
| bus_active | out | 1 | state is not IDLE or WAIT_IDLE |
| frame_valid | out | 1 | pulse: record holds a good frame |
| record | out | 128 | see layout |
| err_stuff, err_form, err_crc | out | 1 | error pulses |

## States (number them in this order so `>=`/`<=` ranges work)
```
0 WAIT_IDLE  1 IDLE  2 ID_A  3 SRR_RTR  4 IDE  5 ID_B  6 RTR  7 RES
8 DLC  9 DATA  10 CRC  11 CRC_DEL  12 ACK  13 ACK_DEL  14 EOF
```

## Registers
`state`(4) `cnt`(7) `id`(29) `rtr` `ide` `dlc`(4) `data`(64) `ts`(24), and the pulse outputs.

## Combinational helpers
```
dlc_next   = {dlc[2:0], rx_bit}                     # DLC after this bit
bytes_next = 0 if rtr else min(dlc_next, 8)
bytes_now  = 0 if rtr else min(dlc, 8)
data_bits  = bytes_now * 8
record     = {ide, rtr, 00, dlc, 000, id, ts, data}  # 8+32+24+64 = 128 bits
```

## Pseudocode
```
on every rising clock edge:
    if reset: state = WAIT_IDLE, clear everything; stop
    clear the pulse outputs (frame_valid, err_*) to 0

    if stuff_err:
        err_stuff = 1; state = WAIT_IDLE; cnt = 0

    else if state == WAIT_IDLE:                     # need 11 recessive bits
        if sample:
            if rx_bit == 0:  cnt = 0
            elif cnt == 10:  cnt = 0; state = IDLE
            else:            cnt = cnt + 1

    else if bit_valid:
        case state:
          IDLE:     if rx_bit == 0:                 # SOF
                        clear id, data, rtr, ide, dlc; cnt = 0
                        ts = ts_now                 # timestamp at SOF
                        state = ID_A
          ID_A:     id = id << 1 | rx_bit
                    if cnt == 10: cnt = 0; state = SRR_RTR  else cnt++
          SRR_RTR:  rtr = rx_bit; state = IDE
          IDE:      ide = rx_bit; cnt = 0
                    state = ID_B if rx_bit else RES
          ID_B:     id = id << 1 | rx_bit
                    if cnt == 17: cnt = 0; state = RTR  else cnt++
          RTR:      rtr = rx_bit; state = RES
          RES:      if ide AND cnt == 0: cnt = 1          # r1 then r0
                    else: cnt = 0; state = DLC
          DLC:      dlc = dlc_next
                    if cnt == 3: cnt = 0
                                 state = CRC if bytes_next == 0 else DATA
                    else cnt++
          DATA:     data[63 - cnt] = rx_bit
                    if cnt == data_bits - 1: cnt = 0; state = CRC  else cnt++
          CRC:      if cnt == 14: cnt = 0; state = CRC_DEL  else cnt++
          CRC_DEL:  if rx_bit == 0:  err_form = 1; state = WAIT_IDLE
                    elif crc != 0:   err_crc  = 1; state = WAIT_IDLE
                    else:            state = ACK
          ACK:      state = ACK_DEL                       # ignore value
          ACK_DEL:  if rx_bit == 0: err_form = 1; state = WAIT_IDLE
                    else: cnt = 0; state = EOF
          EOF:      if rx_bit == 0: err_form = 1; state = WAIT_IDLE
                    elif cnt == 5: frame_valid = 1; cnt = 0; state = IDLE
                    else cnt++
```

## Things to get right
- Count with `cnt == N-1` for an N-bit field.
- In SRR_RTR the bit is RTR for standard frames but SRR for extended ones; RTR state overwrites it.
- 29-bit IDs come out naturally: 11 bits shifted in, then 18 more.
- Data bit order: first bit on the bus is the MSB of byte 0, so it goes to `data[63]`.
- Accept the frame at the 6th EOF bit (CAN rule for receivers), then go straight to IDLE so back-to-back frames work.
