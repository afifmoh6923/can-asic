# Build a CAN Capture Chip in Verilog — Tutorial

This tutorial walks you through writing a listen-only CAN 2.0B receiver chip,
one module at a time, until it is ready for an FPGA and a Tiny Tapeout
submission. It assumes you know some programming (C or Python) and that you
know roughly what a CAN bus is. It does not assume any Verilog.

**How to use this kit**

| Folder | What's in it | Who writes it |
|---|---|---|
| `docs/TUTORIAL.md` | this file: concepts and how to write each module | — |
| `pseudocode/` | one file per module: ports, registers, step-by-step logic | — |
| `src/` | **your** Verilog. Each file has the ports filled in and a TODO body | **you** |
| `reference/` | my complete Verilog for comparison | done |
| `test/` | cocotb testbench for the whole chip + `test/unit/` per-module tests | done |

The loop for every module is:

1. Read the tutorial section (the *why*).
2. Open its `pseudocode/` file (the *what*).
3. Write the module in `src/`.
4. Run its test. Fix until it passes.
5. Diff against `reference/` and read the differences. Differences are fine
   as long as the tests pass; the point is to understand *why* each line exists.

---

## Part 0 — Set up the free tools

Everything here is free and open source.

**Linux / WSL (Ubuntu):**
```sh
sudo apt install iverilog gtkwave yosys
pip install cocotb==2.1.0 pytest
```
**macOS:** `brew install icarus-verilog yosys` and `pip install cocotb pytest`.
For waveforms install [Surfer](https://surfer-project.org/) or GTKWave.

Check it works by running the reference design:
```sh
cd test
make SRC_DIR=$PWD/../reference      # 10 tests should PASS
cd unit
SRC_DIR=$PWD/../../reference python -m pytest -v test_units.py   # 3 PASS
```
Then run `make` with no arguments. That tests **your** `src/`, which is empty,
so everything fails. Your job is to turn those into passes.

To look at waveforms after a run: `gtkwave tb.fst` (or `surfer tb.fst`).
Waveforms are the single most useful debugging tool in hardware. Use them often.

---

## Part 1 — Just enough Verilog

Hardware description is not programming. You are describing **wires and
flip-flops that all exist at the same time**, not steps that run in order.
Keep that picture in your head and most of Verilog makes sense.

### 1.1 A module is a chip block with pins
```verilog
module adder (
    input  wire [7:0] a,
    input  wire [7:0] b,
    output wire [8:0] sum
);
  assign sum = a + b;     // a permanent wire: sum always equals a + b
endmodule
```
`[7:0]` means 8 bits, bit 7 is the most significant.

### 1.2 Two kinds of logic

**Combinational** = gates. Output changes as soon as inputs change. No memory.
```verilog
assign y = a & b;                 // AND gate
assign z = sel ? x1 : x0;         // multiplexer
always @(*) begin                 // bigger combinational logic
  case (op)
    2'd0: r = a + b;
    2'd1: r = a - b;
    default: r = 8'd0;            // ALWAYS give a default, or you get a latch
  endcase
end
```

**Sequential** = flip-flops. They only update on the clock edge, and they
remember their value until the next edge.
```verilog
always @(posedge clk) begin
  if (!rst_n) count <= 8'd0;      // synchronous, active-low reset
  else        count <= count + 8'd1;
end
```

### 1.3 The one rule you must not break
- In `always @(posedge clk)` use **non-blocking** `<=`.
- In `always @(*)` use **blocking** `=`.

With `<=`, every right-hand side is read *before* any left-hand side changes,
which is exactly how real flip-flops behave. This is why a 2-FF synchronizer
works:
```verilog
always @(posedge clk) begin
  meta   <= d;
  stable <= meta;   // gets the OLD meta, not d. Two flops, as intended.
end
```
With `=` instead, `stable` would get `d` in the same clock and you'd have one
flop, not two.

### 1.4 `wire` vs `reg`
- `wire`: driven by `assign` or a module output.
- `reg`: assigned inside an `always` block. (It does **not** always mean a
  flip-flop: a `reg` assigned in `always @(*)` is plain gates.)

### 1.5 Numbers
`4'd9` = 4-bit decimal 9. `8'hFF` = 8-bit hex FF. `1'b0` = one bit zero.
Always give a width; un-sized numbers are 32 bits and cause surprises.

### 1.6 Vectors and slicing
```verilog
reg [28:0] id;
id <= {id[27:0], rx_bit};          // shift left, new bit in at the bottom
wire [3:0] hi = byte_in[7:4];      // slice
wire [7:0] b  = frame[127 - 8*k -: 8];   // 8 bits ending at 127-8k, k can vary
```
`{a, b}` concatenates. `{4{1'b1}}` repeats: `4'b1111`.

### 1.7 Parameters
```verilog
module fifo #(parameter DEPTH = 2) ( ... );
fifo #(.DEPTH(4)) u_fifo ( ... );   // override when you instantiate
```

### 1.8 Instantiating a module
```verilog
can_crc15 u_crc (
    .clk(clk), .rst_n(rst_n),
    .clear(crc_clear), .enable(crc_en), .bit_in(rx_bit),
    .crc(crc)
);
```
Always connect by name (`.port(signal)`), never by position.

### 1.9 State machines
Every non-trivial block in this chip is a state machine:
```verilog
localparam [1:0] S_IDLE = 2'd0, S_RUN = 2'd1, S_DONE = 2'd2;
reg [1:0] state;

always @(posedge clk) begin
  if (!rst_n) state <= S_IDLE;
  else case (state)
    S_IDLE: if (start) state <= S_RUN;
    S_RUN:  if (finished) state <= S_DONE;
    S_DONE: state <= S_IDLE;
    default: state <= S_IDLE;
  endcase
end
```

### 1.10 Habits for chip-bound Verilog
- Start every file with `` `default_nettype none `` so a typo in a signal name
  is an error instead of a silent new wire.
- One clock (`clk`) for everything. No `posedge` on any other signal.
- Reset every control register. Big data storage (the FIFO memory) can skip
  reset to save area.
- No `#delays`, no `initial` blocks in design code. Those are for testbenches.

---

## Part 2 — Just enough CAN

### 2.1 Bits on the wire
CAN is a two-wire differential bus. The transceiver turns it into one logic
pin for us (the SN65HVD230's `R` pin):

- **Recessive = 1**: nobody is driving. Bus idle is all 1s.
- **Dominant = 0**: someone is driving. A 0 always beats a 1.

Our chip only reads `R`. It has no transmit pin at all, so it can never
disturb a tractor's bus.

### 2.2 The frame
```
Standard (CAN 2.0A, 11-bit ID)
 SOF | ID[10:0] | RTR | IDE=0 | r0 | DLC[3:0] | DATA 0-8 bytes | CRC[14:0] | CRC del | ACK | ACK del | EOF(7x1)

Extended (CAN 2.0B, 29-bit ID) — what ISOBUS/J1939 uses
 SOF | ID[28:18] | SRR=1 | IDE=1 | ID[17:0] | RTR | r1 | r0 | DLC | DATA | CRC | CRC del | ACK | ACK del | EOF
```
- **SOF**: a single dominant bit that starts a frame.
- **RTR**: 1 = remote frame (a request, no data bytes).
- **IDE**: 0 = standard, 1 = extended.
- **DLC**: number of data bytes (values 9–15 still mean 8 bytes).
- **CRC**: 15-bit checksum over SOF..DATA.
- **ACK**: the transmitter sends 1; every receiver that got it right pulls it to 0.
  We're listen-only, so we don't ACK and we ignore this bit.
- **EOF**: seven 1s.

### 2.3 Bit stuffing
CAN has no separate clock wire, so receivers re-align on edges. Long runs of
equal bits have no edges, so the transmitter inserts an opposite bit after
every 5 equal bits, from SOF to the end of the CRC:
```
data on bus:   0 0 0 0 0 [1] 1 1 1 1 [0] 1 ...
                         ^stuff       ^stuff (the first stuff 1 counts toward the next run)
```
Six equal bits in a row inside a frame is illegal. Nodes use exactly that,
six dominant bits, as an **error flag** to kill a frame on purpose.

### 2.4 Bit timing
A bit is divided into **time quanta (TQ)**. We use 16 TQ per bit:
```
 | SYNC | ............ PHASE 1 ............ | PHASE 2 |
 TQ: 0    1  2  3  4  5  6  7  8  9 10 11 12 13 | 14 15
                                                ^ sample point = 14/16 = 87.5 %
```
J1939/ISOBUS asks for a sample point around 87.5 %. Sampling late in the bit
gives the bus time to settle after long cables.

Our clock and the transmitter's clock are never exactly equal, so we
re-align on recessive→dominant edges (Part 3.2).

---

## Part 3 — The modules

Block diagram:
```
ui_in[0] CAN RX ─► sync ─► bit_timing ─► destuff ─► rx_fsm ──► fifo ──► host_if ◄─► spi_slave ◄─► ESP32
                              ▲             ▲         │ ▲                  ▲
                              └─hard_sync───┴stuff_en─┘ │                  │
                                          crc15 ◄─crc_en┘   timestamp ─────┘(ts into rx_fsm)
```
Write them in the order below. Each one builds on the last.

### 3.1 `can_sync` — synchronizer
*Pseudocode:* `pseudocode/01_can_sync.md`

**Concept.** Input pins change at random times relative to our clock. If a
flip-flop samples a signal exactly as it changes, its output can hover between
0 and 1 (metastability) for a short time. If two different parts of the
design read that hovering value, one may see 0 and the other 1, and your state
machine goes somewhere impossible. The cure: pass every async input through two
flip-flops before using it.

**How to write it.** Two registers, one `always @(posedge clk)`, non-blocking
assignments. Add a `RESET_VAL` parameter so CAN RX resets to 1 (idle) and SCK
to 0.

**Common mistakes.** Using `=` (collapses to one flop). Using the raw pin
somewhere else "just for one thing".

**Test.** It has no standalone test; the full chip tests exercise it.

### 3.2 `can_bit_timing` — when to look at the bus
*Pseudocode:* `pseudocode/02_can_bit_timing.md`

**Concept.** Two counters:
- `pre_cnt` counts clocks up to `brp`, then wraps. Each wrap is one TQ.
- `tq_cnt` counts TQs 0..15 within the bit.

When `tq_cnt == 13` and a TQ ends, we pulse `sample` and grab `rx`.

At 16 MHz and 250 kbit/s: 16 MHz / 250 k = 64 clocks per bit = 16 TQ × 4
clocks. So `brp = 3`.

**Synchronization** is what makes this module interesting:

- **Hard sync.** When the bus is idle and RX falls (SOF), reset both counters
  to 0. The bit starts *now*.
- **Resync.** Inside a frame, every recessive→dominant edge should land at TQ 0.
  If it lands at TQ *e*:
  - *e* ≤ 13 (before the sample point): the transmitter is slow. We move
    `tq_cnt` back by up to SJW = 2 TQ, which stretches phase 1.
  - *e* > 13: the edge is really the start of the next bit and the transmitter
    is fast. We jump `tq_cnt` forward by up to SJW, which shortens phase 2.

  If the error is within SJW we just snap to 0.

Why limit to SJW? A glitch shouldn't be able to yank the sample point around.
And only one resync per bit, and only after a recessive sample, both for the
same reason.

**How to write it.** One `always @(posedge clk)` with an `if / else if` chain
in priority order: hard sync → resync → TQ tick → count. Detect the falling
edge with a delayed copy: `falling_edge = rx_d & ~rx`.

**How much clock error can we take?** With phase 2 = 2 TQ and SJW = 2 the
CAN formula gives about ±0.48 %. The random test uses ±0.3 % plus 40 ns jitter.

**Common mistakes.** Sampling when `tq_cnt` *becomes* 13 instead of when TQ 13
*ends* (off by one TQ, still works but sample point is 81 %). Resyncing on
rising edges. Forgetting `sample <= 0` as the default so it stays high.

**Test.** `make TESTCASE=test_standard_frame`, then the whole suite.
`test_random_frames_clock_tolerance` is the one that really proves resync works:
try setting `SJW` to 0 and watch it fail.

### 3.3 `can_destuff` — removing stuff bits
*Pseudocode:* `pseudocode/03_can_destuff.md`

**Concept.** Count equal bits. After 5, the next bit is a stuff bit: drop it,
and if it *isn't* the opposite value, that's a stuff error.

**Design choice: combinational outputs.** `bit_valid` and `stuff_err` are
`assign`s, not registers. The frame FSM sees them in the same clock as
`sample`, so everything stays in lock-step and there's no extra delay to track.

**How to write it.**
- Registers: `run_len` (3 bits), `last_bit`.
- `is_stuff = enable && run_len == 5`.
- On `sample`: if the bit is different, or it was a stuff bit, or stuffing is
  off → `run_len = 1, last_bit = rx_bit`. Else `run_len + 1`.

**The `enable` input.** The FSM turns stuffing on from the first ID bit until
the CRC delimiter position. Why include the delimiter position? If the last 5
CRC bits are equal, a stuff bit comes *after* the CRC, where the delimiter
would be. With `enable` still on, the de-stuffer drops it and the FSM sees the
real delimiter next.

**Test.** `cd test/unit && python -m pytest -v test_units.py -k destuff`

### 3.4 `can_crc15` — the checksum
*Pseudocode:* `pseudocode/04_can_crc15.md`

**Concept.** A CRC is the remainder of dividing your bit stream by a fixed
polynomial, using XOR instead of subtraction. In hardware it's a shift
register with a few XOR gates, one bit per clock:
```
feedback = bit_in ^ crc[14]
crc      = (crc << 1) ^ (feedback ? 15'h4599 : 0)
```
0x4599 is CAN's polynomial x¹⁵+x¹⁴+x¹⁰+x⁸+x⁷+x⁴+x³+1 (without the x¹⁵ term).

**The receiver trick.** Don't store the received CRC and compare. Keep
shifting the received CRC bits into the same register. Mathematically, a
message followed by its own CRC divides evenly, so a good frame leaves the
register at **zero**. That saves 15 flip-flops and a 15-bit comparator.

**How to write it.** Five lines. `clear` resets it while idle.

**Test.** `python -m pytest -v test_units.py -k crc15`. It checks your output
against `can_model.crc15()` for 50 random messages, then checks the zero trick.

### 3.5 `can_timestamp`
*Pseudocode:* `pseudocode/05_can_timestamp.md`

**Concept.** A free-running counter. 28 bits wide, we output the top 24, so it
ticks every 16 clocks = 1 µs at 16 MHz. The FSM copies it at SOF. Capturing in
hardware means the timestamp is exact even if the ESP32 is busy with Wi-Fi for
milliseconds. This is the main thing a plain ESP32 TWAI peripheral can't give
you, and a good interview talking point.

**Test.** `make TESTCASE=test_timestamps` checks that two frames 1,000+ µs apart
have timestamps that differ by the right amount (±2 µs).

### 3.6 `can_rx_fsm` — the frame decoder
*Pseudocode:* `pseudocode/06_can_rx_fsm.md`

This is the heart of the chip, and the largest module. Take your time.

**Concept.** One state per frame field, and a shared counter `cnt` for
multi-bit fields. On every `bit_valid` pulse, store the bit and decide whether
the field is finished.

```
WAIT_IDLE ──11 recessive──► IDLE ──SOF──► ID_A ─11─► SRR_RTR ─► IDE ─┬─0─► RES(1) ─► DLC ─► DATA? ─► CRC ─► CRC_DEL ─► ACK ─► ACK_DEL ─► EOF ─6─► IDLE
     ▲                                                               └─1─► ID_B ─18─► RTR ─► RES(2) ┘
     └──────────────────────── any error ─────────────────────────────────────────────────────────────────┘
```

**Key ideas.**
1. **Field boundaries by counting.** An N-bit field is done when `cnt == N-1`.
2. **IDs by shifting.** Shift the 11 base bits in, then (extended) 18 more, into
   the same 29-bit register. The 29-bit ID falls out with no extra logic.
3. **SRR vs RTR.** Bit 12 is RTR in a standard frame but SRR in an extended one.
   Store it as `rtr` anyway, and overwrite it in state `RTR` if the frame turns
   out to be extended.
4. **Data placement.** The first data bit is the MSB of byte 0, so write
   `data[63 - cnt]`. Short frames leave the unused low bytes as 0 (cleared at SOF).
5. **DLC lookahead.** In the last DLC bit, decide whether to go to `DATA` or
   skip to `CRC`. The register `dlc` isn't updated yet, so compute
   `dlc_next = {dlc[2:0], rx_bit}` combinationally.
6. **Errors.** Stuff error in any state; CRC delimiter, ACK delimiter, or EOF bit
   dominant = form error; CRC register not zero at the delimiter = CRC error.
   On any error, drop the frame and go to `WAIT_IDLE`.
7. **Why WAIT_IDLE needs 11 recessive bits.** After an error, other nodes send
   error flags of varying length. A delimiter (8) + intermission (3) = 11
   recessive bits means the bus is truly idle. Same after reset, so we don't
   start decoding in the middle of a frame.
8. **Accept at the 6th EOF bit.** That's what the CAN spec says receivers do.
   Then go straight to IDLE so a frame starting right after the 3-bit
   intermission isn't missed.
9. **Control outputs.** The FSM drives `hard_sync_en`, `stuff_en`, `crc_en`,
   `crc_clear`. Number the states so these are simple ranges
   (`state >= S_ID_A && state <= S_CRC`).

**Output record (128 bits = 16 bytes):**
```
byte 0      {IDE, RTR, 0, 0, DLC[3:0]}
bytes 1-4   ID (right-aligned, big-endian)
bytes 5-7   timestamp
bytes 8-15  data[0..7]
```

**Debugging tip.** Open `tb.fst`, add `user_project.u_fsm.state`,
`.cnt`, `.u_timing.sample` and `can_rx`. Step through a frame field by field.
Compare against `CanFrame(...).bus_bits()` printed in Python.

**Test.** The full suite, starting with `test_standard_frame`, then
`test_extended_j1939_frame`, `test_short_and_remote_frames`, and the three error
tests.

### 3.7 `can_fifo`
*Pseudocode:* `pseudocode/07_can_fifo.md`

**Concept.** A circular buffer: write pointer, read pointer, count. Pointers
wrap automatically because DEPTH is a power of two. If it's full, drop the
new frame and pulse `overflow`.

**Why only 2 entries?** No SRAM on Tiny Tapeout, so storage is flip-flops.
Each entry is 128 flops, and that is most of the chip's area. At 250 kbit/s a
frame takes at least ~200 µs, and the ESP32 can read a frame over SPI in
~100 µs, so two entries is enough if the ESP32 services IRQ promptly. If you
use more tiles, raise DEPTH to 4.

**Test.** `python -m pytest -v test_units.py -k fifo`, then `make TESTCASE=test_fifo_overflow`.

### 3.8 `spi_slave`
*Pseudocode:* `pseudocode/08_spi_slave.md`

**Concept.** SPI mode 0: SCK idles low, both sides sample on the rising edge
and change data on the falling edge. CS low frames a transaction.

**Oversampling.** We don't clock flip-flops from SCK (that would be a second
clock domain, which is harder to get right). Instead we synchronize SCK like
any other input and detect its edges with our 16 MHz clock. Rule of thumb:
SCK ≤ clk/8 → 2 MHz. A 16-byte frame then reads in ~70 µs.

**How to write it.** Edge-detect SCK and CS. On SCK rise, shift MOSI in and
count bits; on the 8th, output `rx_byte` and pulse `rx_valid`. On SCK fall,
shift `tx_shift` left; when a byte has just finished, load the next `tx_byte`
instead. On CS fall, load the first byte so MISO is valid before the first
rising edge.

### 3.9 `can_host_if` — the command set
*Pseudocode:* `pseudocode/09_can_host_if.md`

**Concept.** Turns SPI bytes into actions. First byte = command; later bytes
are replies or arguments. Actions that change state (pop a frame, clear flags)
happen when CS rises, so an aborted transfer doesn't lose data.

The status byte goes out *during* the command byte, so the ESP32 always learns
FIFO count and error flags without an extra transaction.

**Sticky flags.** Errors are short pulses; the ESP32 can't see a pulse. So
they set flags that stay high until a STATUS read clears them.

**Test.** `make TESTCASE=test_brp_write_500k` and `test_fifo_overflow`.

### 3.10 `project.v` — top level
*Pseudocode:* `pseudocode/10_project_top.md`

Instantiate everything and wire the pins. Tiny Tapeout gives you `ui_in[7:0]`
(inputs), `uo_out[7:0]` (outputs) and `uio[7:0]` (bidirectional, unused here,
so `uio_oe = 0`). Every output must be driven. List unused inputs in an
`_unused` wire so the linter doesn't complain.

---

## Part 4 — Verification (what makes this resume-worthy)

The testbench (`test/test.py`) has a pure-Python CAN transmitter model in
`test/can_model.py`. It builds the real bit stream (CRC, stuffing, ACK, EOF)
and drives it onto `can_rx` with realistic timing. An SPI master model reads
frames back and checks every byte.

| Test | What it proves |
|---|---|
| `test_standard_frame` | basic path, IRQ, SPI read, pop |
| `test_extended_j1939_frame` | 29-bit IDs |
| `test_short_and_remote_frames` | DLC 0, 3, RTR, DLC > 8 |
| `test_timestamps` | µs timestamps captured at SOF |
| `test_fifo_overflow` | back-to-back frames, FIFO full, sticky flag clear |
| `test_crc_error_rejected` | bad CRC dropped, recovery |
| `test_error_frame_recovery` | error flag mid-frame, recovery, retransmission |
| `test_form_error_eof` | dominant bit in EOF |
| `test_brp_write_500k` | runtime bit-rate change |
| `test_random_frames_clock_tolerance` | 25 random frames, ±0.3 % clock error, jitter |

Ideas to extend it (good for interviews):
- Record a real ISOBUS capture with a logic analyzer, convert it to a bit list
  and replay it through `drive_bits`.
- Add an overload frame test and a test with a stuff bit right after the CRC.
- Add functional coverage counters (how many frames had a stuff bit after
  the CRC, how many DLC values were seen).
- Run the same tests on the gate-level netlist (`make GATES=yes`), which the
  Tiny Tapeout GDS action produces for you.

---

## Part 5 — FPGA prototype

Before spending money on silicon, run it on an FPGA with real tractor traffic.

1. **Board:** iCEBreaker (iCE40UP5K, fully open toolchain) is the easiest. A
   Tang Nano 9K also works. The template's
   `.github/workflows/fpga.yaml` can build a bitstream for the Tiny Tapeout ASIC
   Simulator board (iCE40UP5K).
2. **Toolchain:** `yosys` + `nextpnr-ice40` + `icepack` (all in the OSS CAD Suite).
3. **Clock:** the iCEBreaker has a 12 MHz oscillator. Either use a PLL to make
   16 MHz, or keep 12 MHz and set BRP: 12 MHz / (16 × 3) = 250 k → `brp = 2`
   (send `0x03 0x02` over SPI at startup).
4. **Wrapper:** write a small top that maps the board pins to `ui_in`/`uo_out`
   and instantiates `tt_um_can_capture`.
5. **Wiring:** SN65HVD230 `R` → CAN_RX pin, its `D` tied high through a resistor
   (never transmit), 3.3 V and GND. ESP32-S3 SPI: SCK, CS, MOSI, MISO, plus IRQ to a GPIO.
6. **ESP32 code:** on IRQ, `spi_transfer([0x02] + [0]*16)`, parse the record,
   push it over Wi-Fi. Keep SPI clock ≤ 2 MHz.

---

## Part 6 — Tiny Tapeout

1. Put this folder in a **public GitHub repo** made from the Tiny Tapeout
   template (it already has `info.yaml`, `docs/info.md`, `src/config.json` and
   the GitHub Actions).
2. Rename the top module to `tt_um_<yourgithubname>_can_capture` in
   `src/project.v`, `info.yaml` and `test/tb.v`.
3. Make sure `src/` holds your finished design and all tests pass.
4. Push. The **gds** action runs LibreLane (synthesis, place & route, timing,
   DRC, LVS) on SkyWater 130 nm. Look at its summary: utilization and any
   timing violations. If it fails with a placement error, increase `tiles` in
   `info.yaml` (this design is ~520 flip-flops and ~1,400 gates; 2x2 tiles should
   fit, try 1x2 if you're brave).
5. The **docs** action builds your datasheet page from `docs/info.md`.
6. Submit at [app.tinytapeout.com](https://app.tinytapeout.com) for the next open
   shuttle. Check the current shuttle's dates and tile price on the site,
   because they change between shuttles.

---

## Part 7 — Resume and interview notes

> Designed and verified a listen-only CAN 2.0B controller ASIC in Verilog
> (SkyWater 130 nm, Tiny Tapeout): bit timing with hard/soft sync, de-stuffing,
> CRC-15, error detection, µs hardware timestamps, frame FIFO and SPI host
> interface. Built a cocotb verification environment with a Python CAN bus
> model (randomized frames, ±0.3 % clock skew, error injection). Integrated
> with an ESP32-S3 for wireless ISOBUS telemetry.

Be ready to explain:
- Why two flip-flops for synchronizers (metastability, MTBF).
- How resync and SJW work, and the clock-tolerance limit.
- The CRC zero-remainder trick.
- Why the stuff bit after the CRC needs special care.
- Area trade-offs: why the FIFO is 2 deep, why memory has no reset.
- Why the SPI is oversampled instead of clocked by SCK.
