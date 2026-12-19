/*
 * can_bit_timing.v - CAN bit timing, synchronization and sampling
 *
 * Each CAN bit is split into TQ_PER_BIT "time quanta" (TQ). One TQ lasts
 * (brp + 1) clock cycles. The bus level is sampled once per bit, at the end
 * of TQ number SAMPLE_TQ.
 *
 *   TQ index:  0 | 1 2 3 ... 13 | 14 15
 *             sync  phase 1     ^ phase 2
 *                               sample point (14/16 = 87.5%, J1939 style)
 *
 * The transmitter's clock is never exactly the same as ours, so we
 * re-align on every recessive (1) -> dominant (0) edge:
 *   - Hard sync : while the bus is idle, the falling edge of Start Of Frame
 *                 restarts the bit at TQ 0.
 *   - Resync    : inside a frame, an edge that arrives late (before the
 *                 sample point) or early (after it) moves our TQ counter
 *                 by up to SJW quanta toward where the edge says we should be.
 *
 * Example: 16 MHz clock, 250 kbit/s ISOBUS -> 16e6 / (250e3 * 16) = 4 clocks
 * per TQ -> brp = 3.
 *
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module can_bit_timing #(
    parameter TQ_PER_BIT = 16,
    parameter SAMPLE_TQ  = 13,
    parameter SJW        = 2
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] brp,           // clocks per TQ, minus 1
    input  wire       rx,            // synchronized CAN RX (1 = recessive)
    input  wire       hard_sync_en,  // 1 while the frame decoder waits for SOF
    output reg        sample,        // 1-clock strobe at the sample point
    output reg        rx_bit         // bus value captured at the sample point
);

  reg [7:0] pre_cnt;     // counts clocks inside one TQ
  reg [3:0] tq_cnt;      // which TQ of the bit we are in (0..15)
  reg       rx_d;        // rx delayed 1 clock, for edge detection
  reg       resynced;    // only one resync allowed between sample points

  wire falling_edge = rx_d & ~rx;
  wire tq_tick      = (pre_cnt == brp);

  always @(posedge clk) begin
    if (!rst_n) begin
      pre_cnt  <= 8'd0;
      tq_cnt   <= 4'd0;
      rx_d     <= 1'b1;
      resynced <= 1'b0;
      sample   <= 1'b0;
      rx_bit   <= 1'b1;
    end else begin
      rx_d   <= rx;
      sample <= 1'b0;

      if (falling_edge && hard_sync_en) begin
        // ---- Hard synchronization: the SOF edge starts a new bit ----
        pre_cnt  <= 8'd0;
        tq_cnt   <= 4'd0;
        resynced <= 1'b1;

      end else if (falling_edge && rx_bit && !resynced && tq_cnt != 4'd0) begin
        // ---- Resynchronization (only on recessive -> dominant) ----
        // tq_cnt here is the "phase error": how far into the bit the edge
        // arrived. The edge should have been at TQ 0.
        resynced <= 1'b1;
        if (tq_cnt <= SAMPLE_TQ) begin
          // Edge is LATE (transmitter is slower). Stretch phase 1 by moving
          // our counter back, at most SJW quanta.
          if (tq_cnt <= SJW) begin
            tq_cnt  <= 4'd0;
            pre_cnt <= 8'd0;
          end else begin
            tq_cnt  <= tq_cnt - SJW[3:0];
          end
        end else begin
          // Edge is EARLY (transmitter is faster); it belongs to the next
          // bit. Shorten phase 2 by jumping forward, at most SJW quanta.
          if ((TQ_PER_BIT - tq_cnt) <= SJW) begin
            tq_cnt  <= 4'd0;
            pre_cnt <= 8'd0;
          end else begin
            tq_cnt  <= tq_cnt + SJW[3:0];
          end
        end

      end else if (tq_tick) begin
        // ---- Normal time-quantum counting ----
        pre_cnt <= 8'd0;
        if (tq_cnt == SAMPLE_TQ) begin
          sample   <= 1'b1;
          rx_bit   <= rx;
          resynced <= 1'b0;
        end
        tq_cnt <= (tq_cnt == TQ_PER_BIT - 1) ? 4'd0 : tq_cnt + 4'd1;

      end else begin
        pre_cnt <= pre_cnt + 8'd1;
      end
    end
  end

endmodule
