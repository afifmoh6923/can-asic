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

  reg [WIDTH-1:0]  mem [0:DEPTH-1];
  reg [ADDR_W-1:0] wr_ptr, rd_ptr;

  assign empty    = (count == 0);
  assign full     = (count == DEPTH);
  assign dout     = mem[rd_ptr];
  assign overflow = push && full;

  wire do_push = push && !full;
  wire do_pop  = pop  && !empty;

  // The memory itself has no reset (saves area); count says what is valid.
  always @(posedge clk) begin
    if (do_push) mem[wr_ptr] <= din;
  end

  always @(posedge clk) begin
    if (!rst_n) begin
      wr_ptr <= 0;
      rd_ptr <= 0;
      count  <= 0;
    end else begin
      if (do_push) wr_ptr <= wr_ptr + 1'b1;
      if (do_pop)  rd_ptr <= rd_ptr + 1'b1;
      case ({do_push, do_pop})
        2'b10:   count <= count + 1'b1;
        2'b01:   count <= count - 1'b1;
        default: count <= count;
      endcase
    end
  end

endmodule
