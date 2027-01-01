// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: 8 general-purpose outputs in a register and 8 inputs.
// in_i must be synchronous.

`ifndef __GPIO__
`define __GPIO__

module gpio (
  input  logic        clk_i,
  input  logic        rst_ni,        // asynchronous, active low

  input  logic        we_i,          // write GPIO_OUT
  input  logic [31:0] wdata_i,
  output logic [ 7:0] out_o,

  input  logic [ 7:0] in_i,
  output logic [ 7:0] in_o           // GPIO_IN
);

  assign write = we_i;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni)    out_o = '0;
    else if (write) out_o = wdata_i;
  end

  assign in_o = in_i;

endmodule // gpio

`endif
