/*
 * can_host_if.v - SPI command decoder (the ESP32's view of the chip)
 *
 * Every transaction: pull CS low, send a command byte, clock out N more
 * bytes, raise CS. While the command byte is being sent, the chip returns
 * the STATUS byte, so the ESP32 always gets status for free.
 *
 *   0x01 STATUS     : reply = status byte (repeats). Raising CS clears the
 *                     sticky error flags.
 *   0x02 READ_FRAME : reply = 16-byte frame record (oldest frame). Raising
 *                     CS after at least 1 reply byte pops the frame.
 *   0x03 WRITE_BRP  : next MOSI byte is written to the bit-rate prescaler.
 *   0x04 READ_BRP   : reply = current prescaler.
 *
 * Status byte: {overflow, crc_err, stuff_or_form_err, bus_active,
 *               fifo_full, fifo_count[2:0]}
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_host_if #(
    parameter [7:0] DEFAULT_BRP = 8'd3     // 250 kbit/s at 16 MHz
) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         cs_n,          // synchronized chip select
    input  wire         rx_valid,
    input  wire [7:0]   rx_byte,
    output reg  [7:0]   tx_byte,

    input  wire [127:0] frame,         // FIFO head
    input  wire         fifo_empty,
    input  wire         fifo_full,
    input  wire [2:0]   fifo_count,
    input  wire         bus_active,
    input  wire         ev_overflow,   // event strobes -> sticky flags
    input  wire         ev_crc,
    input  wire         ev_err,

    output reg          pop,
    output reg  [7:0]   brp,
    output reg          flag_overflow,
    output reg          flag_crc,
    output reg          flag_err
);

  localparam [7:0] CMD_STATUS     = 8'h01,
                   CMD_READ_FRAME = 8'h02,
                   CMD_WRITE_BRP  = 8'h03,
                   CMD_READ_BRP   = 8'h04;

  reg [7:0] cmd;
  reg [4:0] byte_idx;   // bytes completed in this transaction (saturates)
  reg       cs_q;

  wire [7:0] status = {flag_overflow, flag_crc, flag_err, bus_active,
                       fifo_full, fifo_count};

  wire       cs_rise  = cs_n & ~cs_q;
  wire [3:0] frame_ix = byte_idx[3:0] - 4'd1;     // which record byte

  // ---- What to send next (combinational) ----
  always @(*) begin
    if (byte_idx == 5'd0) tx_byte = status;
    else case (cmd)
      CMD_STATUS:     tx_byte = status;
      CMD_READ_FRAME: tx_byte = (byte_idx <= 5'd16) ? frame[127 - 8*frame_ix -: 8] : 8'h00;
      CMD_READ_BRP:   tx_byte = brp;
      default:        tx_byte = 8'h00;
    endcase
  end

  always @(posedge clk) begin
    if (!rst_n) begin
      cmd           <= 8'h00;
      byte_idx      <= 5'd0;
      cs_q          <= 1'b1;
      pop           <= 1'b0;
      brp           <= DEFAULT_BRP;
      flag_overflow <= 1'b0;
      flag_crc      <= 1'b0;
      flag_err      <= 1'b0;
    end else begin
      cs_q <= cs_n;
      pop  <= 1'b0;

      // Sticky flags: set by events, cleared by a STATUS read.
      if (ev_overflow) flag_overflow <= 1'b1;
      if (ev_crc)      flag_crc      <= 1'b1;
      if (ev_err)      flag_err      <= 1'b1;

      if (cs_rise) begin
        // ---- End of transaction ----
        if (cmd == CMD_READ_FRAME && byte_idx >= 5'd2 && !fifo_empty)
          pop <= 1'b1;
        if (cmd == CMD_STATUS && byte_idx >= 5'd1) begin
          flag_overflow <= ev_overflow;
          flag_crc      <= ev_crc;
          flag_err      <= ev_err;
        end
        cmd      <= 8'h00;
        byte_idx <= 5'd0;
      end else if (cs_n) begin
        byte_idx <= 5'd0;
      end else if (rx_valid) begin
        if (byte_idx == 5'd0)
          cmd <= rx_byte;
        else if (cmd == CMD_WRITE_BRP && byte_idx == 5'd1)
          brp <= rx_byte;
        if (byte_idx != 5'd31) byte_idx <= byte_idx + 5'd1;
      end
    end
  end

endmodule
