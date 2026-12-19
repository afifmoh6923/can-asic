# 05 — can_timestamp

**File to write:** `src/can_timestamp.v`  
**Tested by:** `test_timestamps` in `test/test.py`.

## Interface
| Port | Dir | Width | Meaning |
|---|---|---|---|
| clk, rst_n | in | 1 | |
| ts | out | WIDTH | timestamp |

Parameters: `WIDTH = 24`, `PRESCALE_BITS = 4`.

## Pseudocode
```
register count, WIDTH + PRESCALE_BITS bits wide

on every rising clock edge:
    if reset: count = 0
    else:     count = count + 1

ts = top WIDTH bits of count       (drop the low PRESCALE_BITS bits)
```

## Things to get right
- Dropping 4 low bits divides by 16: at 16 MHz one tick is 1 µs.
- 24 bits wrap after 2^24 µs ≈ 16.7 s. The ESP32 handles wrap-around in software.
