# CAN Capture ASIC (Tiny Tapeout, SKY130)

A listen-only CAN 2.0A/2.0B receiver chip for sniffing ISOBUS/J1939 traffic:
bit timing and sync, de-stuffing, CRC-15, error detection, µs hardware
timestamps, a 2-frame FIFO, and an SPI interface for an ESP32-S3.

| Path | Contents |
|---|---|
| [docs/TUTORIAL.md](docs/TUTORIAL.md) | Start here. Verilog basics, CAN basics, then every module explained |
| [pseudocode/](pseudocode/) | One file per module, in build order (01 → 10) |
| [src/](src/) | **Your** Verilog. Ports are filled in; bodies are TODO |
| [reference/](reference/) | Complete reference Verilog to compare against |
| [test/](test/) | cocotb testbench + Python CAN bus model |
| [test/unit/](test/unit/) | Per-module tests (CRC, de-stuffer, FIFO) |
| [docs/info.md](docs/info.md) | Tiny Tapeout datasheet page (pinout, SPI commands) |

## Quick start

```sh
sudo apt install iverilog yosys gtkwave     # or brew install icarus-verilog yosys
pip install -r test/requirements.txt

cd test
make SRC_DIR=$PWD/../reference              # reference design: 10/10 pass
make                                        # your src/: fails until you write it
make TESTCASE=test_standard_frame           # one test
gtkwave tb.fst                              # look at waveforms

cd unit
python -m pytest -v test_units.py -k crc15  # one module at a time
```

## Before submitting to Tiny Tapeout

- `src/` must contain the finished design (yours, or copy `reference/*.v` in).
- Rename `tt_um_can_capture` to `tt_um_<github_username>_can_capture` in
  `src/project.v`, `info.yaml` and `test/tb.v`.
- The GitHub `test` action tests `src/`, so it stays red until your code passes.

Design size (Yosys generic synth): ~520 flip-flops, ~1,400 gates →
`tiles: "2x2"` in `info.yaml`.
