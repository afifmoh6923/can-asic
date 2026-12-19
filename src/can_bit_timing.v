/*
 * can_bit_timing.v - CAN bit timing, synchronization and sampling
 *
 * Each CAN bit is split into TQ_PER_BIT "time quanta" (TQ). One TQ lasts
 * (brp + 1) clock cycles. The bus level is sampled once per bit, at the end
 * of TQ number SAMPLE_TQ.
 *
 *   TQ index:  0 | 1 2 3 ... 13 | 14 15
 *             sync  phase 1     ^ phase 2
 *                               sample point (14/16 = 87.5%, J1939 style)
 *
 * The transmitter's clock is never exactly the same as ours, so we
 * re-align on every recessive (1) -> dominant (0) edge:
 *   - Hard sync : while the bus is idle, the falling edge of Start Of Frame
 *                 restarts the bit at TQ 0.
 *   - Resync    : inside a frame, an edge that arrives late (before the
 *                 sample point) or early (after it) moves our TQ counter
 *                 by up to SJW quanta toward where the edge says we should be.
 *
 * Example: 16 MHz clock, 250 kbit/s ISOBUS -> 16e6 / (250e3 * 16) = 4 clocks
 * per TQ -> brp = 3.
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_bit_timing #(
    parameter TQ_PER_BIT = 16,
    parameter SAMPLE_TQ  = 13,
    parameter SJW        = 2
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] brp,           // clocks per TQ, minus 1
    input  wire       rx,            // synchronized CAN RX (1 = recessive)
    input  wire       hard_sync_en,  // 1 while the frame decoder waits for SOF
    output reg        sample,        // 1-clock strobe at the sample point
    output reg        rx_bit         // bus value captured at the sample point
);

  // ------------------------------------------------------------------
  // TODO: write this module yourself.
  //   Pseudocode : pseudocode/02_can_bit_timing.md
  //   Tutorial   : docs/TUTORIAL.md
  //   Reference  : reference/can_bit_timing.v  (try not to peek until you're stuck!)
  // ------------------------------------------------------------------

endmodule
