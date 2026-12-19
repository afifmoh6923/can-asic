/*
 * can_timestamp.v - free-running timestamp counter
 *
 * A (WIDTH + PRESCALE_BITS)-bit counter that increments every clock. The top
 * WIDTH bits are the timestamp, so one timestamp tick = 2^PRESCALE_BITS clocks.
 * With a 16 MHz clock and PRESCALE_BITS = 4, one tick = 1 microsecond, and a
 * 24-bit timestamp wraps every 16.7 seconds (the ESP32 tracks wrap-arounds).
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_timestamp #(
    parameter WIDTH         = 24,
    parameter PRESCALE_BITS = 4
) (
    input  wire             clk,
    input  wire             rst_n,
    output wire [WIDTH-1:0] ts
);

  // ------------------------------------------------------------------
  // TODO: write this module yourself.
  //   Pseudocode : pseudocode/05_can_timestamp.md
  //   Tutorial   : docs/TUTORIAL.md
  //   Reference  : reference/can_timestamp.v  (try not to peek until you're stuck!)
  // ------------------------------------------------------------------

endmodule
