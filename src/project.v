/*
 * project.v - Tiny Tapeout top level: listen-only CAN 2.0B capture chip
 *
 *   SN65HVD230 R pin --> ui_in[0]  can_rx
 *   ESP32 SPI        --> ui_in[1]  sck, ui_in[2] cs_n, ui_in[3] mosi
 *                    <-- uo_out[0] miso, uo_out[1] irq (frame waiting)
 *
 * The chip never drives the CAN bus (no TX pin at all).
 *
 * Rename the module to tt_um_<your_github_username>_can_capture before
 * submitting, and update info.yaml and test/tb.v to match.
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module tt_um_can_capture (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered
    input  wire       clk,      // clock (16 MHz nominal)
    input  wire       rst_n     // reset_n - low to reset
);

  // ------------------------------------------------------------------
  // TODO: write this module yourself.
  //   Pseudocode : pseudocode/10_project_top.md
  //   Tutorial   : docs/TUTORIAL.md
  //   Reference  : reference/project.v  (try not to peek until you're stuck!)
  // ------------------------------------------------------------------

endmodule
