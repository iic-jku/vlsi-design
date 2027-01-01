// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: Top level of the soc macro: the pins.

`default_nettype none
`ifndef __SOC_TOP__
`define __SOC_TOP__

module soc_top (
  input  logic        clk_i,
  input  logic        rst_ni,       // active low
  input  logic        boot_i,       // high at reset: load the program over the UART

  input  logic        uart_rx_i,
  output logic        uart_tx_o,
  input  logic [ 7:0] gpio_i,
  output logic [ 7:0] gpio_o,

  output logic        sram_men_o,
  output logic        sram_wen_o,
  output logic        sram_ren_o,
  output logic [ 9:0] sram_addr_o,
  output logic [31:0] sram_din_o,
  output logic [31:0] sram_bm_o,
  input  logic [31:0] sram_dout_i,

  output logic [ 3:0] ext_addr_o,
  output logic [31:0] ext_wdata_o,
  output logic        ext_we_o,
  output logic        ext_re_o,
  input  logic [31:0] ext_rdata_i
);

  soc soc_0 (
    .clk_i       (clk_i),
    .rst_ni      (rst_ni),
    .boot_i      (boot_i),
    .uart_rx_i   (uart_rx_i),
    .uart_tx_o   (uart_tx_o),
    .gpio_i      (gpio_i),
    .gpio_o      (gpio_o),
    .sram_men_o  (sram_men_o),
    .sram_wen_o  (sram_wen_o),
    .sram_ren_o  (sram_ren_o),
    .sram_addr_o (sram_addr_o),
    .sram_din_o  (sram_din_o),
    .sram_bm_o   (sram_bm_o),
    .sram_dout_i (sram_dout_i),
    .ext_addr_o  (ext_addr_o),
    .ext_wdata_o (ext_wdata_o),
    .ext_we_o    (ext_we_o),
    .ext_re_o    (ext_re_o),
    .ext_rdata_i (ext_rdata_i)
  );

endmodule // soc_top

`endif
`default_nettype wire
