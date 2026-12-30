// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: UART receiver, 8N1, least significant bit first. It samples each
// bit in its center, half a bit after the falling edge of the start bit plus
// whole bits, and drops a byte whose stop bit is low. rx_i must be synchronous.

`default_nettype none
`ifndef __UART_RX__
`define __UART_RX__

module uart_rx (
  input  logic        clk_i,
  input  logic        rst_ni,       // asynchronous, active low

  input  logic [15:0] div_i,        // clock cycles per bit
  input  logic        rx_i,

  output logic        valid_o,      // pulse, data_o holds a new byte
  output logic [ 7:0] data_o
);

  typedef enum logic [1:0] {S_IDLE, S_START, S_DATA, S_STOP} state_t;

  // fsm_encoding none keeps the encoding as written. Otherwise the fsm pass of the synthesis
  // re-encodes the state, and EQY can no longer pair its flip-flops in RTL and netlist.
  (* fsm_encoding = "none" *) state_t state_q;
  logic [ 2:0] bit_q;
  logic [15:0] count_q;             // clock cycles to the next sample

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q <= S_IDLE;
      bit_q   <= '0;
      count_q <= '0;
      data_o  <= '0;
      valid_o <= 1'b0;
    end else begin
      valid_o <= 1'b0;
      if (state_q != S_IDLE && count_q != 16'd0) begin
        count_q <= count_q - 16'd1;
      end else begin
        case (state_q)
          S_IDLE: if (!rx_i) begin
            state_q <= S_START;
            count_q <= 16'd0;                            // to the start bit
          end

          S_START: begin
            if (rx_i) state_q <= S_IDLE;                // a glitch, not a start bit
            else begin
              state_q <= S_DATA;
              bit_q   <= '0;
              count_q <= div_i - 16'd1;
            end
          end

          S_DATA: begin
            data_o  <= {rx_i, data_o[7:1]};
            bit_q   <= bit_q + 3'd1;
            count_q <= div_i - 16'd1;
            if (bit_q == 3'd7) state_q <= S_STOP;
          end

          S_STOP: begin
            valid_o <= rx_i;
            state_q <= S_IDLE;
          end

          default: state_q <= S_IDLE;
        endcase
      end
    end
  end

endmodule // uart_rx

`endif
`default_nettype wire
