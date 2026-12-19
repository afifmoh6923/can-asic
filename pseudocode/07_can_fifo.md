# 07 — can_fifo

**File to write:** `src/can_fifo.v`  
**Unit test:** `cd test/unit && python -m pytest -v test_units.py -k fifo`

## Interface
| Port | Dir | Width | Meaning |
|---|---|---|---|
| clk, rst_n | in | 1 | |
| push, din | in | 1, WIDTH | write a frame |
| pop | in | 1 | discard the oldest frame |
| dout | out | WIDTH | oldest frame |
| empty, full | out | 1 | |
| count | out | ADDR_W+1 | number of frames stored |
| overflow | out | 1 | combinational: push while full |

Parameters: `WIDTH = 128`, `DEPTH = 2`, `ADDR_W = 1`.

## Pseudocode
```
memory mem[DEPTH] of WIDTH bits   (no reset)
wr_ptr, rd_ptr : ADDR_W bits;  count : ADDR_W+1 bits

empty    = count == 0
full     = count == DEPTH
dout     = mem[rd_ptr]
overflow = push AND full
do_push  = push AND NOT full
do_pop   = pop  AND NOT empty

on every rising clock edge:
    if do_push: mem[wr_ptr] = din

on every rising clock edge:
    if reset: wr_ptr = 0, rd_ptr = 0, count = 0
    else:
        if do_push: wr_ptr = wr_ptr + 1      # wraps on its own
        if do_pop:  rd_ptr = rd_ptr + 1
        if do_push and not do_pop: count++
        if do_pop and not do_push: count--
```

## Things to get right
- Pointers wrap automatically because DEPTH is a power of two.
- Push and pop in the same clock leave `count` unchanged.
- Each entry is 128 flip-flops of silicon. This is why DEPTH is 2.
