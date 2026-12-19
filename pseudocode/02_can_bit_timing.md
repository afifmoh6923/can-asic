# 02 — can_bit_timing (time quanta, sync, sample point)

**File to write:** `src/can_bit_timing.v`  
**Tested by:** every top-level test (`test/test.py`), especially `test_random_frames_clock_tolerance`.

## Interface
| Port | Dir | Width | Meaning |
|---|---|---|---|
| clk, rst_n | in | 1 | |
| brp | in | 8 | clocks per time quantum, minus 1 (3 → 4 clocks) |
| rx | in | 1 | synchronized CAN RX, 1 = recessive |
| hard_sync_en | in | 1 | 1 while the frame decoder is idle waiting for SOF |
| sample | out | 1 | one-clock pulse at the sample point |
| rx_bit | out | 1 | bus value captured at that sample point |

Parameters: `TQ_PER_BIT = 16`, `SAMPLE_TQ = 13`, `SJW = 2`.

## Registers
- `pre_cnt` (8): clocks inside the current TQ
- `tq_cnt` (4): which TQ of the bit we are in, 0..15
- `rx_d` (1): rx one clock ago (edge detector)
- `resynced` (1): already resynchronized since the last sample point
- `sample`, `rx_bit` (outputs, registered)

## Combinational helpers
```
falling_edge = rx_d is 1 AND rx is 0
tq_tick      = pre_cnt equals brp
```

## Pseudocode
```
on every rising clock edge:
    if reset:
        pre_cnt = 0, tq_cnt = 0, rx_d = 1, resynced = 0, sample = 0, rx_bit = 1
        stop

    rx_d   = rx
    sample = 0                                   # default: no pulse

    if falling_edge AND hard_sync_en:            # --- HARD SYNC (SOF) ---
        pre_cnt = 0
        tq_cnt  = 0
        resynced = 1

    else if falling_edge AND rx_bit == 1 AND not resynced AND tq_cnt != 0:
        resynced = 1                             # --- RESYNC ---
        phase_error = tq_cnt
        if phase_error <= SAMPLE_TQ:             # edge came LATE
            if phase_error <= SJW:
                tq_cnt = 0, pre_cnt = 0          # fully re-align
            else:
                tq_cnt = tq_cnt - SJW            # move back by SJW only
        else:                                    # edge came EARLY (next bit)
            if (TQ_PER_BIT - phase_error) <= SJW:
                tq_cnt = 0, pre_cnt = 0          # start the new bit now
            else:
                tq_cnt = tq_cnt + SJW            # jump forward by SJW only

    else if tq_tick:                             # --- NORMAL COUNTING ---
        pre_cnt = 0
        if tq_cnt == SAMPLE_TQ:
            sample   = 1
            rx_bit   = rx
            resynced = 0
        if tq_cnt == TQ_PER_BIT - 1: tq_cnt = 0
        else:                        tq_cnt = tq_cnt + 1

    else:
        pre_cnt = pre_cnt + 1
```

## Things to get right
- Only resync on a recessive→dominant edge (`rx_bit == 1` means the last bit we sampled was recessive).
- At most one resync between two sample points (`resynced` flag).
- Sample point = end of TQ 13 = 14/16 = 87.5 % of the bit.
- Bit rate = f_clk / ((brp + 1) × 16). 16 MHz, brp 3 → 250 kbit/s.
