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

  localparam TS_W       = 24;
  localparam FIFO_DEPTH = 2;
  localparam FIFO_AW    = 1;

  // ---------------- Input synchronizers ----------------
  wire can_rx, spi_sck, spi_cs_n, spi_mosi;
  can_sync #(.RESET_VAL(1'b1)) u_sync_rx  (.clk(clk), .rst_n(rst_n), .d(ui_in[0]), .q(can_rx));
  can_sync #(.RESET_VAL(1'b0)) u_sync_sck (.clk(clk), .rst_n(rst_n), .d(ui_in[1]), .q(spi_sck));
  can_sync #(.RESET_VAL(1'b1)) u_sync_cs  (.clk(clk), .rst_n(rst_n), .d(ui_in[2]), .q(spi_cs_n));
  can_sync #(.RESET_VAL(1'b0)) u_sync_mosi(.clk(clk), .rst_n(rst_n), .d(ui_in[3]), .q(spi_mosi));

  // ---------------- CAN receive path ----------------
  wire [7:0]      brp;
  wire            sample, rx_bit, hard_sync_en;
  wire            stuff_en, bit_valid, stuff_err;
  wire            crc_en, crc_clear;
  wire [14:0]     crc;
  wire [TS_W-1:0] ts_now;
  wire            bus_active, frame_valid, err_stuff, err_form, err_crc;
  wire [127:0]    record;

  can_bit_timing u_timing (
      .clk(clk), .rst_n(rst_n), .brp(brp), .rx(can_rx),
      .hard_sync_en(hard_sync_en), .sample(sample), .rx_bit(rx_bit));

  can_destuff u_destuff (
      .clk(clk), .rst_n(rst_n), .enable(stuff_en), .sample(sample),
      .rx_bit(rx_bit), .bit_valid(bit_valid), .stuff_err(stuff_err));

  can_crc15 u_crc (
      .clk(clk), .rst_n(rst_n), .clear(crc_clear), .enable(crc_en),
      .bit_in(rx_bit), .crc(crc));

  can_timestamp #(.WIDTH(TS_W), .PRESCALE_BITS(4)) u_ts (
      .clk(clk), .rst_n(rst_n), .ts(ts_now));

  can_rx_fsm #(.TS_W(TS_W)) u_fsm (
      .clk(clk), .rst_n(rst_n),
      .sample(sample), .rx_bit(rx_bit), .bit_valid(bit_valid),
      .stuff_err(stuff_err), .crc(crc), .ts_now(ts_now),
      .hard_sync_en(hard_sync_en), .stuff_en(stuff_en), .crc_en(crc_en),
      .crc_clear(crc_clear), .bus_active(bus_active),
      .frame_valid(frame_valid), .record(record),
      .err_stuff(err_stuff), .err_form(err_form), .err_crc(err_crc));

  // ---------------- Frame FIFO ----------------
  wire [127:0]       fifo_dout;
  wire               fifo_empty, fifo_full, fifo_overflow, pop;
  wire [FIFO_AW:0]   fifo_count;

  can_fifo #(.WIDTH(128), .DEPTH(FIFO_DEPTH), .ADDR_W(FIFO_AW)) u_fifo (
      .clk(clk), .rst_n(rst_n),
      .push(frame_valid), .din(record),
      .pop(pop), .dout(fifo_dout),
      .empty(fifo_empty), .full(fifo_full), .count(fifo_count),
      .overflow(fifo_overflow));

  // ---------------- SPI host interface ----------------
  wire       miso, rx_valid;
  wire [7:0] rx_byte, tx_byte;
  wire       flag_overflow, flag_crc, flag_err;

  spi_slave u_spi (
      .clk(clk), .rst_n(rst_n), .sck(spi_sck), .cs_n(spi_cs_n),
      .mosi(spi_mosi), .miso(miso),
      .rx_valid(rx_valid), .rx_byte(rx_byte), .tx_byte(tx_byte));

  can_host_if u_host (
      .clk(clk), .rst_n(rst_n), .cs_n(spi_cs_n),
      .rx_valid(rx_valid), .rx_byte(rx_byte), .tx_byte(tx_byte),
      .frame(fifo_dout), .fifo_empty(fifo_empty), .fifo_full(fifo_full),
      .fifo_count({{(2-FIFO_AW){1'b0}}, fifo_count}),
      .bus_active(bus_active),
      .ev_overflow(fifo_overflow), .ev_crc(err_crc),
      .ev_err(err_stuff | err_form),
      .pop(pop), .brp(brp),
      .flag_overflow(flag_overflow), .flag_crc(flag_crc), .flag_err(flag_err));

  // ---------------- Debug: toggles at every sample point ----------------
  reg sample_toggle;
  always @(posedge clk) begin
    if (!rst_n)      sample_toggle <= 1'b0;
    else if (sample) sample_toggle <= ~sample_toggle;
  end

  // ---------------- Pins ----------------
  assign uo_out = {flag_overflow,   // [7] FIFO overflowed (sticky)
                   flag_err,        // [6] stuff/form error seen (sticky)
                   flag_crc,        // [5] CRC error seen (sticky)
                   can_rx,          // [4] synchronized RX (scope/LA probe)
                   sample_toggle,   // [3] toggles at each sample point
                   bus_active,      // [2] frame in progress
                   ~fifo_empty,     // [1] IRQ: frame waiting
                   miso};           // [0] SPI MISO
  assign uio_out = 8'h00;
  assign uio_oe  = 8'h00;           // all bidirectional pins are inputs

  wire _unused = &{ena, ui_in[7:4], uio_in, 1'b0};

endmodule
