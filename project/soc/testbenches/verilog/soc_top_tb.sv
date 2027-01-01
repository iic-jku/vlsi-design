// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: Self-checking Verilog testbench of soc_top for make sim-rtl-verilog.
// A behavioral SRAM of 1024 x 32 bits with a bit mask, read data one cycle after
// the request as in the SRAM macro of the PDK, starts with fw/build/isa_test.hex.
// 16 registers stand in for the ext block. The test passes when GPIO_OUT shows
// 0x55, the end code of the program, and fails on 0x80 plus a check number or a
// timeout. make -C fw builds the program, sim-rtl-verilog runs it first.

`timescale 1ns/1ps
`default_nettype none

module soc_top_tb;

  localparam real CLK_PERIOD_NS = 1.0e9 / `CLK_FREQ_DEFAULT;
  localparam int  MAX_CYCLES    = 40_000;

  logic       clk = 1'b0, rst_n = 1'b0;
  logic       uart_tx;
  logic [7:0] gpio_o;

  logic        sram_men, sram_wen, sram_ren;
  logic [ 9:0] sram_addr;
  logic [31:0] sram_din, sram_bm, sram_dout;
  logic [ 3:0] ext_addr;
  logic [31:0] ext_wdata, ext_rdata;
  logic        ext_we, ext_re;

  always #(CLK_PERIOD_NS / 2) clk = ~clk;

  soc_top dut (
    .clk_i       (clk),
    .rst_ni      (rst_n),
    .boot_i      (1'b0),
    .uart_rx_i   (1'b1),
    .uart_tx_o   (uart_tx),
    .gpio_i      (8'h00),
    .gpio_o      (gpio_o),
    .sram_men_o  (sram_men),
    .sram_wen_o  (sram_wen),
    .sram_ren_o  (sram_ren),
    .sram_addr_o (sram_addr),
    .sram_din_o  (sram_din),
    .sram_bm_o   (sram_bm),
    .sram_dout_i (sram_dout),
    .ext_addr_o  (ext_addr),
    .ext_wdata_o (ext_wdata),
    .ext_we_o    (ext_we),
    .ext_re_o    (ext_re),
    .ext_rdata_i (ext_rdata)
  );

  // SRAM: a write changes the bits whose mask bit is set, a read returns the word in the next cycle
  logic [31:0] mem [1024];
  always_ff @(posedge clk) begin
    if (sram_men && sram_wen) mem[sram_addr] <= (mem[sram_addr] & ~sram_bm) | (sram_din & sram_bm);
    if (sram_men && sram_ren) sram_dout <= mem[sram_addr];
  end

  // A stand-in for the ext block: 16 registers
  logic [31:0] ext_regs [16];
  always_ff @(posedge clk) begin
    if (ext_we) ext_regs[ext_addr] <= ext_wdata;
  end
  assign ext_rdata = ext_regs[ext_addr];

  initial begin
    $dumpfile("soc_top_tb.vcd");
    $dumpvars(1, soc_top_tb);
    for (int i = 0; i < 1024; i++) mem[i] = 32'd0;
    $readmemh("../../fw/build/isa_test.hex", mem);
    repeat (5) @(posedge clk);
    @(negedge clk) rst_n = 1'b1;
    for (int cycle = 0; cycle < MAX_CYCLES; cycle++) begin
      @(negedge clk);
      if (gpio_o == 8'h55) begin
        $display("PASS: isa_test ends with GPIO_OUT = 0x55 after %0d cycles", cycle);
        $finish;
      end
      if (gpio_o[7]) begin
        $display("FAIL: isa_test fails in check %0d (GPIO_OUT = 0x%02h)", gpio_o[6:0], gpio_o);
        $fatal(1);
      end
      if (^gpio_o === 1'bx) begin
        $display("FAIL: GPIO_OUT is X after %0d cycles", cycle);
        $fatal(1);
      end
    end
    $display("FAIL: no end code on GPIO_OUT after %0d cycles", MAX_CYCLES);
    $fatal(1);
  end

  /* verilator lint_off UNUSEDSIGNAL */
  logic unused;
  assign unused = uart_tx ^ ext_re;
  /* verilator lint_on UNUSEDSIGNAL */

endmodule

`default_nettype wire
