/*
 * can_rx_fsm.v - CAN 2.0A/2.0B frame decoder (listen-only)
 *
 * Walks through the fields of a CAN data/remote frame, one de-stuffed bit
 * at a time:
 *
 *  Standard (11-bit ID):
 *   SOF | ID[10:0] | RTR | IDE=0 | r0 | DLC[3:0] | DATA | CRC[14:0] | CRC del | ACK | ACK del | EOF x7
 *  Extended (29-bit ID):
 *   SOF | ID[28:18] | SRR | IDE=1 | ID[17:0] | RTR | r1 | r0 | DLC | DATA | CRC | ...
 *
 * Errors detected (frame is thrown away, then we wait for 11 recessive bits):
 *   - stuff error : 6 equal bits inside the stuffed region
 *   - CRC error   : CRC register not zero at the CRC delimiter
 *   - form error  : CRC delimiter, ACK delimiter or EOF bit is dominant
 *
 * This node is listen-only: it never drives the bus, so it never sends ACK
 * or error flags. The ACK slot value is ignored.
 *
 * A good frame is reported with a 1-clock `frame_valid` strobe and a 128-bit
 * record (see `record` below for the layout).
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_rx_fsm #(
    parameter TS_W = 24
) (
    input  wire            clk,
    input  wire            rst_n,

    // from bit timing / de-stuffer / CRC
    input  wire            sample,       // raw sample strobe (every bit)
    input  wire            rx_bit,       // sampled bit value
    input  wire            bit_valid,    // de-stuffed data bit strobe
    input  wire            stuff_err,
    input  wire [14:0]     crc,
    input  wire [TS_W-1:0] ts_now,       // free-running timestamp

    // control outputs
    output wire            hard_sync_en, // we are idle, waiting for SOF
    output wire            stuff_en,     // stuffing applies to the next bit
    output wire            crc_en,       // shift this bit into the CRC
    output wire            crc_clear,
    output wire            bus_active,   // a frame is being received

    // results
    output reg             frame_valid,  // strobe: record holds a good frame
    output wire [127:0]    record,
    output reg             err_stuff,    // strobes
    output reg             err_form,
    output reg             err_crc
);

  // ------------------------------------------------------------------
  // TODO: write this module yourself.
  //   Pseudocode : pseudocode/06_can_rx_fsm.md
  //   Tutorial   : docs/TUTORIAL.md
  //   Reference  : reference/can_rx_fsm.v  (try not to peek until you're stuck!)
  // ------------------------------------------------------------------

endmodule
