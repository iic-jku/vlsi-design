// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: The VHDL uart_tx under the ports of the SystemVerilog one, whose
// reset is active low as in the rest of the soc macro.

`default_nettype none

module uart_tx (
  input  logic        clk_i,
  input  logic        rst_ni,
  input  logic [15:0] div_i,
  input  logic        start_i,
  input  logic [ 7:0] data_i,
  output logic        busy_o,
  output logic        tx_o
);

  uart_tx_vhdl vhdl_0 (
    .clk_i   (clk_i),
    .rst_i   (!rst_ni),
    .div_i   (div_i),
    .start_i (start_i),
    .data_i  (data_i),
    .busy_o  (busy_o),
    .tx_o    (tx_o)
  );

endmodule

`default_nettype wire
