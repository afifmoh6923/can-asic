/*
 * can_fifo.v - small synchronous FIFO for received frames
 *
 * DEPTH entries of WIDTH bits. The frame decoder pushes a finished frame,
 * the SPI side pops it after the ESP32 has read it. If the FIFO is full the
 * new frame is dropped and `overflow` pulses.
 *
 * Storage is plain flip-flops (no SRAM macro), so keep DEPTH small: every
 * entry costs WIDTH flip-flops of chip area.
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_fifo #(
    parameter WIDTH  = 128,
    parameter DEPTH  = 2,        // must be a power of two
    parameter ADDR_W = 1         // log2(DEPTH)
) (
    input  wire              clk,
    input  wire              rst_n,
    input  wire              push,
    input  wire [WIDTH-1:0]  din,
    input  wire              pop,
    output wire [WIDTH-1:0]  dout,      // oldest entry (valid when !empty)
    output wire              empty,
    output wire              full,
    output reg  [ADDR_W:0]   count,
    output wire              overflow   // strobe: push while full
);

  // ------------------------------------------------------------------
  // TODO: write this module yourself.
  //   Pseudocode : pseudocode/07_can_fifo.md
  //   Tutorial   : docs/TUTORIAL.md
  //   Reference  : reference/can_fifo.v  (try not to peek until you're stuck!)
  // ------------------------------------------------------------------

endmodule
