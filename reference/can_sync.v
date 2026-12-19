/*
 * can_sync.v - two flip-flop synchronizer
 *
 * Every pin that comes from outside the chip (CAN RX, SPI SCK/CS/MOSI) changes
 * whenever it likes, not in step with our clock. If a flip-flop samples a
 * signal right as it changes, it can go "metastable" (neither 0 nor 1 for a
 * while). Passing the signal through two flip-flops in a row gives the first
 * one a whole clock period to settle before anything else looks at it.
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_sync #(
    parameter RESET_VAL = 1'b0     // value to hold during reset (CAN idle = 1)
) (
    input  wire clk,
    input  wire rst_n,
    input  wire d,                 // asynchronous input pin
    output wire q                  // synchronized copy, 2 clocks late
);

  reg meta, stable;

  always @(posedge clk) begin
    if (!rst_n) begin
      meta   <= RESET_VAL;
      stable <= RESET_VAL;
    end else begin
      meta   <= d;       // may go metastable
      stable <= meta;    // has had a full cycle to settle
    end
  end

  assign q = stable;

endmodule
