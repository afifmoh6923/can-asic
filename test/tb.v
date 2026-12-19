`default_nettype none
`timescale 1ns / 1ps

/* This testbench just instantiates the module and makes some convenient wires
   that can be driven / tested by the cocotb test.py.
*/
module tb ();

  // Dump the signals to a FST file. You can view it with gtkwave or surfer.
  initial begin
    $dumpfile("tb.fst");
    $dumpvars(0, tb);
    #1;
  end

  // Wire up the inputs and outputs:
  reg clk;
  reg rst_n;
  reg ena;
  // Named testbench pins (assembled into ui_in below)
  reg can_rx;      // from the CAN transceiver, 1 = recessive
  reg spi_sck;
  reg spi_cs_n;
  reg spi_mosi;
  wire [7:0] ui_in = {4'b0000, spi_mosi, spi_cs_n, spi_sck, can_rx};
  reg [7:0] uio_in;
  wire [7:0] uo_out;
  wire [7:0] uio_out;
  wire [7:0] uio_oe;
`ifdef GL_TEST
  wire VPWR = 1'b1;
  wire VGND = 1'b0;
`endif

  tt_um_can_capture user_project (

      // Include power ports for the Gate Level test:
`ifdef GL_TEST
      .VPWR(VPWR),
      .VGND(VGND),
`endif

      .ui_in  (ui_in),    // Dedicated inputs
      .uo_out (uo_out),   // Dedicated outputs
      .uio_in (uio_in),   // IOs: Input path
      .uio_out(uio_out),  // IOs: Output path
      .uio_oe (uio_oe),   // IOs: Enable path (active high: 0=input, 1=output)
      .ena    (ena),      // enable - goes high when design is selected
      .clk    (clk),      // clock
      .rst_n  (rst_n)     // not reset
  );

  // Friendly names for the outputs
  wire spi_miso      = uo_out[0];
  wire irq           = uo_out[1];
  wire bus_active    = uo_out[2];
  wire flag_crc      = uo_out[5];
  wire flag_err      = uo_out[6];
  wire flag_overflow = uo_out[7];

endmodule
