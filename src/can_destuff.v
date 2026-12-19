/*
 * can_destuff.v - CAN bit de-stuffing and stuff-error detection
 *
 * A CAN transmitter never sends more than 5 equal bits in a row between SOF
 * and the end of the CRC. After 5 equal bits it inserts one opposite "stuff"
 * bit, which carries no data. This module:
 *   - counts how many equal bits have been seen in a row,
 *   - after 5, marks the next sampled bit as a stuff bit (bit_valid = 0),
 *   - flags a stuff error if that bit is NOT the opposite value
 *     (6 equal bits = someone is sending an error flag, or noise).
 *
 * Outside the stuffed region (enable = 0) every bit passes straight through.
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_destuff (
    input  wire clk,
    input  wire rst_n,
    input  wire enable,      // 1 while inside SOF..CRC (stuffing applies)
    input  wire sample,      // strobe from bit timing
    input  wire rx_bit,      // sampled bit
    output wire bit_valid,   // strobe: rx_bit is a real data bit
    output wire stuff_err    // strobe: 6 equal bits seen
);

  // ------------------------------------------------------------------
  // TODO: write this module yourself.
  //   Pseudocode : pseudocode/03_can_destuff.md
  //   Tutorial   : docs/TUTORIAL.md
  //   Reference  : reference/can_destuff.v  (try not to peek until you're stuck!)
  // ------------------------------------------------------------------

endmodule
