// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: The SoC behind the pins: CPU, boot loader, UART, GPIO, timer and
// the bus to the SRAM, to the peripheral registers and to the ext block. Every
// read returns its data in the cycle after the request, as the SRAM does.

`default_nettype none
`ifndef __SOC__
`define __SOC__

module soc (
  input  logic        clk_i,
  input  logic        rst_ni,       // asynchronous, active low

  input  logic        boot_i,
  input  logic        uart_rx_i,
  output logic        uart_tx_o,
  input  logic [ 7:0] gpio_i,
  output logic [ 7:0] gpio_o,

  // SRAM RM_IHPSG13_1P_1024x32_c2_bm_bist, enables and bit mask active high
  output logic        sram_men_o,
  output logic        sram_wen_o,
  output logic        sram_ren_o,
  output logic [ 9:0] sram_addr_o,
  output logic [31:0] sram_din_o,
  output logic [31:0] sram_bm_o,
  input  logic [31:0] sram_dout_i,

  // ext block: 16 registers from 0x0001_0100, read data in the same cycle as ext_re_o
  output logic [ 3:0] ext_addr_o,
  output logic [31:0] ext_wdata_o,
  output logic        ext_we_o,
  output logic        ext_re_o,
  input  logic [31:0] ext_rdata_i
);

  // CPU
  logic        cpu_rst_n, bus_req, bus_we, timer_irq;
  logic [31:0] bus_addr, bus_wdata, bus_rdata;
  logic [ 3:0] bus_be;

  cpu cpu_0 (
    .clk_i       (clk_i),
    .rst_ni      (cpu_rst_n),
    .bus_req_o   (bus_req),
    .bus_we_o    (bus_we),
    .bus_addr_o  (bus_addr),
    .bus_wdata_o (bus_wdata),
    .bus_be_o    (bus_be),
    .bus_rdata_i (bus_rdata),
    .irq_timer_i (timer_irq)
  );

  // UART
  logic [15:0] uart_div_q;
  logic        rx_valid, tx_busy, tx_start, cpu_tx_start, boot_tx_start;
  logic [ 7:0] rx_data, tx_data, boot_tx_data;

  uart_rx uart_rx_0 (
    .clk_i   (clk_i),
    .rst_ni  (rst_ni),
    .div_i   (uart_div_q),
    .rx_i    (uart_rx_i),
    .valid_o (rx_valid),
    .data_o  (rx_data)
  );

  uart_tx uart_tx_0 (
    .clk_i   (clk_i),
    .rst_ni  (rst_ni),
    .div_i   (uart_div_q),
    .start_i (tx_start),
    .data_i  (tx_data),
    .busy_o  (tx_busy),
    .tx_o    (uart_tx_o)
  );

  // Boot loader, the CPU stays in reset until it is done
  logic        boot_done, boot_we;
  logic [ 9:0] boot_addr;
  logic [31:0] boot_wdata;

  boot_loader boot_loader_0 (
    .clk_i       (clk_i),
    .rst_ni      (rst_ni),
    .boot_i      (boot_i),
    .rx_valid_i  (rx_valid),
    .rx_data_i   (rx_data),
    .tx_busy_i   (tx_busy),
    .tx_start_o  (boot_tx_start),
    .tx_data_o   (boot_tx_data),
    .mem_we_o    (boot_we),
    .mem_addr_o  (boot_addr),
    .mem_wdata_o (boot_wdata),
    .done_o      (boot_done)
  );

  // The reset of the CPU comes straight from a flip-flop, since a decoded state could glitch
  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) cpu_rst_n <= 1'b0;
    else         cpu_rst_n <= boot_done;
  end

  // Address decoding, the byte lanes come from bus_be
  /* verilator lint_off UNUSEDSIGNAL */
  logic [1:0] unused_byte_addr;
  assign unused_byte_addr = bus_addr[1:0];
  /* verilator lint_on UNUSEDSIGNAL */
  logic       sel_sram, sel_io, sel_ext;
  logic [6:0] io_ofs;
  assign sel_sram = bus_addr[31:12] == 20'd0;
  assign sel_io   = bus_addr[31:16] == `IO_BASE_HI && bus_addr[15:9] == 7'd0;
  assign io_ofs   = bus_addr[8:2];
  assign sel_ext  = sel_io && io_ofs[6:4] == `IO_EXT_BASE_HI;

  logic io_wr, io_rd;
  assign io_wr = bus_req && bus_we && sel_io;
  assign io_rd = bus_req && !bus_we && sel_io;

  // SRAM: the boot loader writes, then the CPU reads and writes
  always_comb begin
    if (!boot_done) begin
      sram_men_o  = boot_we;
      sram_wen_o  = boot_we;
      sram_ren_o  = 1'b0;
      sram_addr_o = boot_addr;
      sram_din_o  = boot_wdata;
      sram_bm_o   = '1;
    end else begin
      sram_men_o  = bus_req && sel_sram;
      sram_wen_o  = bus_req && sel_sram && bus_we;
      sram_ren_o  = bus_req && sel_sram && !bus_we;
      sram_addr_o = bus_addr[11:2];
      sram_din_o  = bus_wdata;
      sram_bm_o   = {{8{bus_be[3]}}, {8{bus_be[2]}}, {8{bus_be[1]}}, {8{bus_be[0]}}};
    end
  end

  // GPIO
  logic [7:0] gpio_in;
  gpio gpio_0 (
    .clk_i   (clk_i),
    .rst_ni  (rst_ni),
    .we_i    (io_wr && io_ofs == `IO_GPIO_OUT),
    .wdata_i (bus_wdata),
    .out_o   (gpio_o),
    .in_i    (gpio_i),
    .in_o    (gpio_in)
  );

  // Timer
  logic [31:0] timer_count, timer_cmp;
  logic [ 2:0] timer_ctrl;
  timer timer_0 (
    .clk_i      (clk_i),
    .rst_ni     (rst_ni),
    .we_count_i (io_wr && io_ofs == `IO_TIMER_COUNT),
    .we_cmp_i   (io_wr && io_ofs == `IO_TIMER_CMP),
    .we_ctrl_i  (io_wr && io_ofs == `IO_TIMER_CTRL),
    .wdata_i    (bus_wdata),
    .count_o    (timer_count),
    .cmp_o      (timer_cmp),
    .ctrl_o     (timer_ctrl),
    .irq_o      (timer_irq)
  );

  // UART registers: a write to UART_TX sends while the transmitter is idle, a read of UART_RX clears rx_valid
  logic       rx_valid_q;
  logic [7:0] rx_data_q;

  assign cpu_tx_start = io_wr && io_ofs == `IO_UART_TX;
  assign tx_start     = boot_done ? cpu_tx_start : boot_tx_start;
  assign tx_data      = boot_done ? bus_wdata[7:0] : boot_tx_data;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      uart_div_q <= `UART_DIV_DEFAULT;
      rx_valid_q <= 1'b0;
      rx_data_q  <= '0;
    end else begin
      if (io_wr && io_ofs == `IO_UART_DIV) uart_div_q <= bus_wdata[15:0];
      if (!boot_done) begin
        rx_valid_q <= 1'b0;
      end else if (rx_valid) begin
        rx_valid_q <= 1'b1;
        rx_data_q  <= rx_data;
      end else if (io_rd && io_ofs == `IO_UART_RX) begin
        rx_valid_q <= 1'b0;
      end
    end
  end

  // ext bus
  assign ext_addr_o  = io_ofs[3:0];
  assign ext_wdata_o = bus_wdata;
  assign ext_we_o    = io_wr && sel_ext;
  assign ext_re_o    = io_rd && sel_ext;

  // Read data of the peripherals, registered to match the latency of the SRAM
  logic [31:0] io_rdata_q;
  logic        rd_sram_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      io_rdata_q <= '0;
      rd_sram_q  <= 1'b0;
    end else begin
      rd_sram_q  <= sel_sram;
      io_rdata_q <= '0;
      if (io_rd) begin
        if (sel_ext) io_rdata_q <= ext_rdata_i;
        else begin
          case (io_ofs)
            `IO_GPIO_OUT:    io_rdata_q <= {24'b0, gpio_o};
            `IO_GPIO_IN:     io_rdata_q <= {24'b0, gpio_in};
            `IO_UART_RX:     io_rdata_q <= {24'b0, rx_data_q};
            `IO_UART_STATUS: io_rdata_q <= {30'b0, rx_valid_q, tx_busy};
            `IO_UART_DIV:    io_rdata_q <= {16'b0, uart_div_q};
            `IO_TIMER_COUNT: io_rdata_q <= timer_count;
            `IO_TIMER_CMP:   io_rdata_q <= timer_cmp;
            `IO_TIMER_CTRL:  io_rdata_q <= {29'b0, timer_ctrl};
            default:         io_rdata_q <= '0;
          endcase
        end
      end
    end
  end

  assign bus_rdata = rd_sram_q ? sram_dout_i : io_rdata_q;

endmodule // soc

`endif
`default_nettype wire
