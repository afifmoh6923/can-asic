# 03 — can_destuff (bit de-stuffing)

**File to write:** `src/can_destuff.v`  
**Unit test:** `cd test/unit && python -m pytest -v test_units.py -k destuff`

## Interface
| Port | Dir | Width | Meaning |
|---|---|---|---|
| clk, rst_n | in | 1 | |
| enable | in | 1 | 1 while stuffing applies (ID field .. CRC delimiter position) |
| sample | in | 1 | sample strobe from bit timing |
| rx_bit | in | 1 | sampled bit |
| bit_valid | out | 1 | **combinational**: this sample is a real data bit |
| stuff_err | out | 1 | **combinational**: 6 equal bits seen |

## Registers
- `run_len` (3): how many equal bits in a row
- `last_bit` (1): value of that run

## Combinational
```
is_stuff  = enable AND run_len == 5
bit_valid = sample AND NOT is_stuff
stuff_err = sample AND is_stuff AND rx_bit == last_bit
```

## Sequential pseudocode
```
on every rising clock edge:
    if reset:
        run_len = 0, last_bit = 1
    else if sample:
        if NOT enable OR is_stuff OR rx_bit != last_bit:
            run_len  = 1            # new run starts with this bit
            last_bit = rx_bit
        else:
            run_len  = run_len + 1
```

## Things to get right
- `bit_valid` and `stuff_err` must be combinational, so the frame decoder sees them in the *same* clock as `sample`.
- A stuff bit starts a new run of length 1. Example: `00000 1 1111 0` — the stuff `1` plus four more `1`s make five, so a stuff `0` follows.
- While `enable` is 0 (idle), each bit simply restarts the run. That way the SOF bit is counted as the first bit of the first run.
