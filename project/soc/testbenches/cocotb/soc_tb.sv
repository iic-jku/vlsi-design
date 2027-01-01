// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: Bench wrapper of soc_top (RTL or netlist) with the SRAM model of
// the PDK and a register file of 16 words on the ext bus. The cocotb bench loads
// programs straight into the memory array of the SRAM model. The plusarg
// +SDF=<file> annotates the delays of an SDF file to the netlist.

`default_nettype none

module soc_tb (
  input  logic       clk_i,
  input  logic       rst_ni,
  input  logic       boot_i,
  input  logic       uart_rx_i,
  output logic       uart_tx_o,
  input  logic [7:0] gpio_i,
  output logic [7:0] gpio_o
);

  logic        sram_men, sram_wen, sram_ren;
  logic [ 9:0] sram_addr;
  logic [31:0] sram_din, sram_bm, sram_dout;
  logic [ 3:0] ext_addr;
  logic [31:0] ext_wdata, ext_rdata;
  logic        ext_we, ext_re;

  soc_top dut (
    .clk_i       (clk_i),
    .rst_ni      (rst_ni),
    .boot_i      (boot_i),
    .uart_rx_i   (uart_rx_i),
    .uart_tx_o   (uart_tx_o),
    .gpio_i      (gpio_i),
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

  RM_IHPSG13_1P_1024x32_c2_bm_bist sram (
    .A_CLK       (clk_i),
    .A_MEN       (sram_men),
    .A_WEN       (sram_wen),
    .A_REN       (sram_ren),
    .A_ADDR      (sram_addr),
    .A_DIN       (sram_din),
    .A_DLY       (1'b1),
    .A_DOUT      (sram_dout),
    .A_BM        (sram_bm),
    .A_BIST_CLK  (1'b0),
    .A_BIST_EN   (1'b0),
    .A_BIST_MEN  (1'b0),
    .A_BIST_WEN  (1'b0),
    .A_BIST_REN  (1'b0),
    .A_BIST_ADDR (10'd0),
    .A_BIST_DIN  (32'd0),
    .A_BIST_BM   (32'd0)
  );

  // A stand-in for the ext block: 16 registers, ext_re only counts the reads
  logic [31:0] ext_regs [0:15];
  int unsigned ext_reads = 0;
  always_ff @(posedge clk_i) begin
    if (ext_we) ext_regs[ext_addr] <= ext_wdata;
    if (ext_re) ext_reads <= ext_reads + 1;
  end
  assign ext_rdata = ext_regs[ext_addr];

  string sdf_file;
  initial begin
    if ($value$plusargs("SDF=%s", sdf_file)) $sdf_annotate(sdf_file, dut);
  end

endmodule

`default_nettype wire
