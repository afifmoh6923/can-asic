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

  reg       sck_d, cs_d;
  reg [2:0] bit_cnt;
  reg [6:0] rx_shift;
  reg [7:0] tx_shift;

  wire sck_rise = ~sck_d &  sck;
  wire sck_fall =  sck_d & ~sck;
  wire cs_fall  =  cs_d  & ~cs_n;

  always @(posedge clk) begin
    if (!rst_n) begin
      sck_d    <= 1'b0;
      cs_d     <= 1'b1;
      bit_cnt  <= 3'd0;
      rx_shift <= 7'd0;
      tx_shift <= 8'd0;
      rx_valid <= 1'b0;
      rx_byte  <= 8'd0;
    end else begin
      sck_d    <= sck;
      cs_d     <= cs_n;
      rx_valid <= 1'b0;

      if (cs_n) begin
        bit_cnt <= 3'd0;
      end else if (cs_fall) begin
        bit_cnt  <= 3'd0;
        tx_shift <= tx_byte;              // first byte ready before 1st edge
      end else if (sck_rise) begin
        rx_shift <= {rx_shift[5:0], mosi};
        bit_cnt  <= bit_cnt + 3'd1;
        if (bit_cnt == 3'd7) begin
          rx_byte  <= {rx_shift, mosi};
          rx_valid <= 1'b1;
        end
      end else if (sck_fall) begin
        if (bit_cnt == 3'd0) tx_shift <= tx_byte;          // next byte
        else                 tx_shift <= {tx_shift[6:0], 1'b0};
      end
    end
  end

  assign miso = cs_n ? 1'b0 : tx_shift[7];

endmodule
