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

  // ------------------------------------------------------------------
  // TODO: write this module yourself.
  //   Pseudocode : pseudocode/09_can_host_if.md
  //   Tutorial   : docs/TUTORIAL.md
  //   Reference  : reference/can_host_if.v  (try not to peek until you're stuck!)
  // ------------------------------------------------------------------

endmodule
