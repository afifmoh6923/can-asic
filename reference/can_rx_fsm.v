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

  // ---------------- State encoding ----------------
  localparam [3:0] S_WAIT_IDLE = 4'd0,   // after reset/error: need 11 recessive bits
                   S_IDLE      = 4'd1,   // bus idle, waiting for SOF
                   S_ID_A      = 4'd2,   // base identifier, 11 bits
                   S_SRR_RTR   = 4'd3,   // RTR (std) or SRR (ext)
                   S_IDE       = 4'd4,   // 0 = standard, 1 = extended
                   S_ID_B      = 4'd5,   // extended identifier, 18 bits
                   S_RTR       = 4'd6,   // RTR of an extended frame
                   S_RES       = 4'd7,   // reserved bits (r0, or r1 r0)
                   S_DLC       = 4'd8,   // data length code, 4 bits
                   S_DATA      = 4'd9,   // 0..64 data bits
                   S_CRC       = 4'd10,  // 15 CRC bits
                   S_CRC_DEL   = 4'd11,  // CRC delimiter (must be 1)
                   S_ACK       = 4'd12,  // ACK slot (ignored)
                   S_ACK_DEL   = 4'd13,  // ACK delimiter (must be 1)
                   S_EOF       = 4'd14;  // end of frame (must be 1)

  reg [3:0]      state;
  reg [6:0]      cnt;        // bit counter inside a field
  reg [28:0]     id;
  reg            rtr, ide;
  reg [3:0]      dlc;
  reg [63:0]     data;
  reg [TS_W-1:0] ts;

  // Data bytes to expect: 0 for remote frames, DLC capped at 8.
  wire [3:0] dlc_next   = {dlc[2:0], rx_bit};          // DLC once 4th bit lands
  wire [3:0] bytes_next = rtr ? 4'd0 : (dlc_next > 4'd8 ? 4'd8 : dlc_next);
  wire [3:0] bytes_now  = rtr ? 4'd0 : (dlc      > 4'd8 ? 4'd8 : dlc);
  wire [6:0] data_bits  = {bytes_now, 3'b000};          // bytes * 8

  // ---------------- Control outputs ----------------
  assign hard_sync_en = (state == S_IDLE);
  assign bus_active   = (state != S_IDLE) && (state != S_WAIT_IDLE);
  // Stuffing covers ID..CRC. It stays on in S_CRC_DEL because a stuff bit
  // may follow the last CRC bit.
  assign stuff_en     = (state >= S_ID_A) && (state <= S_CRC_DEL);
  assign crc_en       = bit_valid && (state >= S_ID_A) && (state <= S_CRC);
  assign crc_clear    = (state == S_IDLE);

  // ---------------- Output record (16 bytes, byte 0 first on SPI) --------
  //  byte 0     : {IDE, RTR, 2'b00, DLC[3:0]}
  //  bytes 1-4  : identifier, right-aligned, 29 bits
  //  bytes 5-7  : timestamp at SOF (24 bits)
  //  bytes 8-15 : data bytes 0..7 (unused bytes are 0)
  assign record = {ide, rtr, 2'b00, dlc, 3'b000, id, ts, data};

  // ---------------- The state machine ----------------
  always @(posedge clk) begin
    if (!rst_n) begin
      state       <= S_WAIT_IDLE;
      cnt         <= 7'd0;
      id          <= 29'd0;
      rtr         <= 1'b0;
      ide         <= 1'b0;
      dlc         <= 4'd0;
      data        <= 64'd0;
      ts          <= {TS_W{1'b0}};
      frame_valid <= 1'b0;
      err_stuff   <= 1'b0;
      err_form    <= 1'b0;
      err_crc     <= 1'b0;
    end else begin
      frame_valid <= 1'b0;
      err_stuff   <= 1'b0;
      err_form    <= 1'b0;
      err_crc     <= 1'b0;

      if (stuff_err) begin
        // Six equal bits: abandon the frame.
        err_stuff <= 1'b1;
        state     <= S_WAIT_IDLE;
        cnt       <= 7'd0;

      end else if (state == S_WAIT_IDLE) begin
        // Bus integration: 11 recessive bits in a row = bus is idle.
        if (sample) begin
          if (!rx_bit)            cnt <= 7'd0;
          else if (cnt == 7'd10) begin cnt <= 7'd0; state <= S_IDLE; end
          else                    cnt <= cnt + 7'd1;
        end

      end else if (bit_valid) begin
        case (state)
          S_IDLE: if (!rx_bit) begin          // dominant = Start Of Frame
            state <= S_ID_A;
            cnt   <= 7'd0;
            id    <= 29'd0;
            data  <= 64'd0;
            rtr   <= 1'b0;
            ide   <= 1'b0;
            dlc   <= 4'd0;
            ts    <= ts_now;                  // hardware timestamp
          end

          S_ID_A: begin
            id <= {id[27:0], rx_bit};
            if (cnt == 7'd10) begin cnt <= 7'd0; state <= S_SRR_RTR; end
            else cnt <= cnt + 7'd1;
          end

          S_SRR_RTR: begin
            rtr   <= rx_bit;                  // true RTR for standard frames
            state <= S_IDE;
          end

          S_IDE: begin
            ide <= rx_bit;
            cnt <= 7'd0;
            state <= rx_bit ? S_ID_B : S_RES;
          end

          S_ID_B: begin
            id <= {id[27:0], rx_bit};
            if (cnt == 7'd17) begin cnt <= 7'd0; state <= S_RTR; end
            else cnt <= cnt + 7'd1;
          end

          S_RTR: begin
            rtr   <= rx_bit;                  // overwrite SRR with real RTR
            state <= S_RES;
          end

          S_RES: begin                        // r0 (std) or r1,r0 (ext)
            if (ide && cnt == 7'd0) cnt <= 7'd1;
            else begin cnt <= 7'd0; state <= S_DLC; end
          end

          S_DLC: begin
            dlc <= dlc_next;
            if (cnt == 7'd3) begin
              cnt   <= 7'd0;
              state <= (bytes_next == 4'd0) ? S_CRC : S_DATA;
            end else cnt <= cnt + 7'd1;
          end

          S_DATA: begin
            data[7'd63 - cnt] <= rx_bit;      // first bit = MSB of byte 0
            if (cnt == data_bits - 7'd1) begin cnt <= 7'd0; state <= S_CRC; end
            else cnt <= cnt + 7'd1;
          end

          S_CRC: begin
            if (cnt == 7'd14) begin cnt <= 7'd0; state <= S_CRC_DEL; end
            else cnt <= cnt + 7'd1;
          end

          S_CRC_DEL: begin
            if (!rx_bit)           begin err_form <= 1'b1; state <= S_WAIT_IDLE; end
            else if (crc != 15'd0) begin err_crc  <= 1'b1; state <= S_WAIT_IDLE; end
            else                   state <= S_ACK;
          end

          S_ACK: state <= S_ACK_DEL;          // listen-only: don't care

          S_ACK_DEL: begin
            if (!rx_bit) begin err_form <= 1'b1; state <= S_WAIT_IDLE; end
            else begin cnt <= 7'd0; state <= S_EOF; end
          end

          S_EOF: begin
            if (!rx_bit) begin err_form <= 1'b1; state <= S_WAIT_IDLE; cnt <= 7'd0; end
            else if (cnt == 7'd5) begin
              // Receivers accept the frame at the 6th EOF bit (CAN spec).
              frame_valid <= 1'b1;
              cnt         <= 7'd0;
              state       <= S_IDLE;
            end else cnt <= cnt + 7'd1;
          end

          default: state <= S_WAIT_IDLE;
        endcase
      end
    end
  end

endmodule
