/*
 * can_crc15.v - serial CAN CRC-15 (polynomial x^15+x^14+x^10+x^8+x^7+x^4+x^3+1)
 *
 * This is a 15-bit linear feedback shift register (LFSR). For each data bit:
 *     feedback = data_bit XOR crc[14]
 *     crc      = crc << 1
 *     if feedback: crc = crc XOR 0x4599
 *
 * Trick used by the receiver: keep feeding the 15 received CRC bits through
 * the same register. If nothing was corrupted, the register ends at zero.
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_crc15 (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clear,     // reset to 0 before a new frame
    input  wire        enable,    // shift one bit in this clock
    input  wire        bit_in,
    output reg  [14:0] crc
);

  localparam [14:0] POLY = 15'h4599;

  wire feedback = bit_in ^ crc[14];

  always @(posedge clk) begin
    if (!rst_n || clear) begin
      crc <= 15'd0;
    end else if (enable) begin
      crc <= {crc[13:0], 1'b0} ^ (feedback ? POLY : 15'd0);
    end
  end

endmodule
