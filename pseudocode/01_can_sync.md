# 01 — can_sync (2-flip-flop synchronizer)

**File to write:** `src/can_sync.v`  
**Test:** none of its own; used by every other test.

## Interface
| Port | Dir | Width | Meaning |
|---|---|---|---|
| clk | in | 1 | system clock |
| rst_n | in | 1 | active-low synchronous reset |
| d | in | 1 | raw pin from outside the chip |
| q | out | 1 | synchronized copy |

Parameter: `RESET_VAL` (what q shows during reset; 1 for CAN RX and CS_N, 0 for SCK and MOSI).

## Registers
- `meta` (1 bit)
- `stable` (1 bit)

## Pseudocode
```
on every rising clock edge:
    if reset is active:
        meta   = RESET_VAL
        stable = RESET_VAL
    else:
        meta   = d          # first stage, may go metastable
        stable = meta       # second stage, settled

q is always stable
```

## Things to get right
- Use non-blocking assignment (`<=`) for both, so `stable` gets the *old* `meta`.
- Nothing else in the chip may look at `d` directly.
