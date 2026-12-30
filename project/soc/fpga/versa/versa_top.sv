// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: Board top of soc_top on the Lattice ECP5 Versa (LFE5UM-45F).
// A PLL makes the 50 MHz of the chip from the 100 MHz oscillator, block RAM
// stands in for the SRAM macro and 16 registers for the ext block. The UART
// goes through the FTDI chip, the DIP switches are GPIO_IN, DIP switch 7 is
// also boot, and the eight LEDs show GPIO_OUT.

`default_nettype none

module versa_top (
  input  logic       clk100_i,
  input  logic       rst_ni,        // reset button
  input  logic       uart_rx_i,
  output logic       uart_tx_o,
  input  logic [7:0] dip_i,
  output logic [7:0] led_o
);

  // Set to 0 if the LEDs turn out to light at a high level
  localparam bit LED_ACTIVE_LOW = 1'b1;

  logic clk, locked;
  pll_50 pll_0 (
    .clkin   (clk100_i),
    .clkout0 (clk),
    .locked  (locked)
  );

  logic        sram_men, sram_wen, sram_ren;
  logic [ 9:0] sram_addr;
  logic [31:0] sram_din, sram_bm, sram_dout;
  logic [ 3:0] ext_addr;
  logic [31:0] ext_wdata, ext_rdata;
  logic        ext_we, ext_re;
  logic [ 7:0] gpio;

  soc_top soc_top_0 (
    .clk_i       (clk),
    .rst_ni      (rst_ni & locked),
    .boot_i      (dip_i[7]),
    .uart_rx_i   (uart_rx_i),
    .uart_tx_o   (uart_tx_o),
    .gpio_i      (dip_i),
    .gpio_o      (gpio),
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

  // SRAM: 1024 words in block RAM, written in byte lanes, since soc_top sets the bit mask per byte
  logic [31:0] mem [0:1023];
  always_ff @(posedge clk) begin
    if (sram_men) begin
      for (int i = 0; i < 4; i++)
        if (sram_wen && sram_bm[8*i]) mem[sram_addr][8*i +: 8] <= sram_din[8*i +: 8];
      if (sram_ren) sram_dout <= mem[sram_addr];
    end
  end

  // ext block: 16 registers, as in the bench, so that fw/ext_test passes
  logic [31:0] ext_regs [0:15];
  always_ff @(posedge clk) begin
    if (ext_we) ext_regs[ext_addr] <= ext_wdata;
  end
  assign ext_rdata = ext_regs[ext_addr];

  assign led_o = LED_ACTIVE_LOW ? ~gpio : gpio;

  // Unused here: the read strobe of the ext bus
  /* verilator lint_off UNUSEDSIGNAL */
  logic unused;
  assign unused = ext_re;
  /* verilator lint_on UNUSEDSIGNAL */

endmodule

`default_nettype wire
