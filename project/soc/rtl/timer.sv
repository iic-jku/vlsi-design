// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: 32-bit timer. While enabled it counts up by one per clock cycle,
// and when it reaches TIMER_CMP it starts again at 0 and sets the match flag,
// which raises the timer interrupt if that is enabled. Writing 1 to bit 2 of
// TIMER_CTRL clears the flag.

`default_nettype none
`ifndef __TIMER__
`define __TIMER__

module timer (
  input  logic        clk_i,
  input  logic        rst_ni,       // asynchronous, active low

  input  logic        we_count_i,
  input  logic        we_cmp_i,
  input  logic        we_ctrl_i,
  input  logic [31:0] wdata_i,

  output logic [31:0] count_o,
  output logic [31:0] cmp_o,
  output logic [ 2:0] ctrl_o,       // flag, interrupt enable, enable

  output logic        irq_o
);

  logic enable_q, irq_en_q, flag_q, match;

  // The count has reached TIMER_CMP
  always_comb begin
    if (enable_q) match = count_o == cmp_o;
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      count_o  <= '0;
      cmp_o    <= '0;
      enable_q <= 1'b0;
      irq_en_q <= 1'b0;
    end else begin
      if (enable_q) begin
        if (match) count_o <= '0;
        else       count_o <= count_o + 32'd1;
      end
      if (we_count_i) count_o <= wdata_i;
      if (we_cmp_i)   cmp_o   <= wdata_i;
      if (we_ctrl_i) begin
        enable_q <= wdata_i[0];
        irq_en_q <= wdata_i[1];
      end
    end
  end

  // The match flag
  initial flag_q = 1'b0;

  always_ff @(posedge clk_i) begin
    if (we_ctrl_i && wdata_i[2])           flag_q <= 1'b0;
    else if (enable_q && match)            flag_q <= 1'b1;
  end

  assign ctrl_o = {flag_q, irq_en_q, enable_q};
  assign irq_o  = flag_q;

endmodule // timer

`endif
`default_nettype wire
