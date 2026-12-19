/*
 * spi_slave.v - SPI mode 0 slave, byte level, oversampled by the system clock
 *
 * SCK, CS_N and MOSI must already be synchronized (can_sync). Because we
 * sample them with our own clock, SCK must be at most clk/8
 * (2 MHz SCK with a 16 MHz clock).
 *
 * Mode 0: SCK idles low, MOSI/MISO are sampled on the rising edge and
 * change on the falling edge. Bytes are MSB first.
 *
 *   - On every 8th rising edge, `rx_valid` pulses with the received byte.
 *   - `tx_byte` is loaded into the shift register when CS_N falls and after
 *     each completed byte, then shifted out on falling edges.
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module spi_slave (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       sck,
    input  wire       cs_n,
    input  wire       mosi,
    output wire       miso,
    output reg        rx_valid,   // strobe: rx_byte is new
    output reg  [7:0] rx_byte,
    input  wire [7:0] tx_byte     // next byte to send
);

  // ------------------------------------------------------------------
  // TODO: write this module yourself.
  //   Pseudocode : pseudocode/08_spi_slave.md
  //   Tutorial   : docs/TUTORIAL.md
  //   Reference  : reference/spi_slave.v  (try not to peek until you're stuck!)
  // ------------------------------------------------------------------

endmodule
