// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: Boot loader in hardware. With boot_i high after the reset it
// reads from the UART a word count N (16 bits, little endian) and then 4N bytes,
// writes them as little-endian words into the SRAM from address 0, sends back
// the 8-bit sum of the data bytes and releases the CPU. With boot_i low it
// releases the CPU at once, so a reset keeps the program in the SRAM.

`default_nettype none
`ifndef __BOOT_LOADER__
`define __BOOT_LOADER__

module boot_loader (
  input  logic        clk_i,
  input  logic        rst_ni,       // asynchronous, active low

  input  logic        boot_i,       // synchronous

  input  logic        rx_valid_i,
  input  logic [ 7:0] rx_data_i,
  input  logic        tx_busy_i,
  output logic        tx_start_o,
  output logic [ 7:0] tx_data_o,

  output logic        mem_we_o,
  output logic [ 9:0] mem_addr_o,   // word address
  output logic [31:0] mem_wdata_o,

  output logic        done_o        // the CPU runs
);

  typedef enum logic [2:0] {S_INIT, S_LEN0, S_LEN1, S_DATA, S_SUM, S_DONE} state_t;

  // fsm_encoding none keeps the encoding as written. Otherwise the fsm pass of the synthesis
  // re-encodes the state, and EQY can no longer pair its flip-flops in RTL and netlist.
  (* fsm_encoding = "none" *) state_t state_q;
  logic [15:0] words_q;             // words left to receive
  logic [ 1:0] byte_q;              // byte position in the current word
  logic [23:0] bytes_q;             // the first three bytes of the current word
  logic [ 7:0] sum_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q    <= S_INIT;
      words_q    <= '0;
      byte_q     <= '0;
      bytes_q    <= '0;
      sum_q      <= '0;
      mem_addr_o <= '0;
    end else begin
      case (state_q)
        S_INIT: begin
          if (boot_i) state_q <= S_LEN0;
          else        state_q <= S_DONE;
        end

        S_LEN0: if (rx_valid_i) begin
          words_q[7:0] <= rx_data_i;
          state_q      <= S_LEN1;
        end

        S_LEN1: if (rx_valid_i) begin
          words_q[15:8] <= rx_data_i;
          if ({rx_data_i, words_q[7:0]} == 16'd0) state_q <= S_SUM;
          else                                    state_q <= S_DATA;
        end

        S_DATA: if (rx_valid_i) begin
          sum_q  <= sum_q + rx_data_i;
          byte_q <= byte_q + 2'd1;
          bytes_q[8*byte_q +: 8] <= rx_data_i;
          if (byte_q == 2'd3) begin
            mem_addr_o <= mem_addr_o + 10'd1;
            words_q    <= words_q - 16'd1;
            if (words_q == 16'd1) state_q <= S_SUM;
          end
        end

        S_SUM: if (!tx_busy_i) state_q <= S_DONE;

        default: ;
      endcase
    end
  end

  // The word is written in the cycle its last byte arrives
  assign mem_we_o    = state_q == S_DATA && rx_valid_i && byte_q == 2'd3;
  assign mem_wdata_o = {rx_data_i, bytes_q};
  assign tx_start_o  = state_q == S_SUM && !tx_busy_i;
  assign tx_data_o   = sum_q;
  assign done_o      = state_q == S_DONE;

endmodule // boot_loader

`endif
`default_nettype wire
