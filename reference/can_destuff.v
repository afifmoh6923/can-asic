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

  reg [2:0] run_len;   // how many equal bits in a row (1..5)
  reg       last_bit;  // value of that run

  wire is_stuff = enable && (run_len == 3'd5);

  assign bit_valid = sample && !is_stuff;
  assign stuff_err = sample && is_stuff && (rx_bit == last_bit);

  always @(posedge clk) begin
    if (!rst_n) begin
      run_len  <= 3'd0;
      last_bit <= 1'b1;
    end else if (sample) begin
      if (!enable || is_stuff || rx_bit != last_bit) begin
        // Start a new run. (A stuff bit also starts a new run, because it
        // can itself be the first of the next 5 equal bits.)
        run_len  <= 3'd1;
        last_bit <= rx_bit;
      end else begin
        run_len  <= run_len + 3'd1;
      end
    end
  end

endmodule
