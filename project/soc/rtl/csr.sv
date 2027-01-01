// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: Machine-mode CSRs of the CPU: mstatus (MIE, MPIE), mie (MTIE),
// mip (MTIP), mtvec (direct mode), mepc and mcause. Other addresses read as zero
// and ignore writes.

`default_nettype none
`ifndef __CSR__
`define __CSR__

module csr (
  input  logic        clk_i,
  input  logic        rst_ni,       // asynchronous, active low

  input  logic [11:0] addr_i,
  output logic [31:0] rdata_o,
  input  logic        we_i,
  input  logic [ 1:0] op_i,         // funct3[1:0]: 01 write, 10 set bits, 11 clear bits
  input  logic [31:0] wdata_i,

  input  logic        trap_i,       // enter the trap handler
  input  logic [31:0] cause_i,
  input  logic [31:2] epc_i,
  input  logic        mret_i,       // return from the trap handler

  input  logic        irq_timer_i,
  output logic        irq_pending_o,
  output logic [31:0] mtvec_o,
  output logic [31:0] mepc_o
);

  logic        mie_q, mpie_q, mtie_q;
  logic [29:0] mtvec_q, mepc_q;
  logic [31:0] mcause_q;

  always_comb begin
    case (addr_i)
      `CSR_MSTATUS: rdata_o = {24'b0, mpie_q, 3'b0, mie_q, 3'b0};
      `CSR_MIE:     rdata_o = {24'b0, mtie_q, 7'b0};
      `CSR_MIP:     rdata_o = {24'b0, irq_timer_i, 7'b0};
      `CSR_MTVEC:   rdata_o = {mtvec_q, 2'b00};
      `CSR_MEPC:    rdata_o = {mepc_q, 2'b00};
      `CSR_MCAUSE:  rdata_o = mcause_q;
      default:      rdata_o = '0;
    endcase
  end

  logic [31:0] wval;
  always_comb begin
    case (op_i)
      2'b10:   wval = rdata_o | wdata_i;
      2'b11:   wval = rdata_o & ~wdata_i;
      default: wval = wdata_i;
    endcase
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      mie_q    <= 1'b0;
      mpie_q   <= 1'b0;
      mtie_q   <= 1'b0;
      mtvec_q  <= '0;
      mepc_q   <= '0;
      mcause_q <= '0;
    end else if (trap_i) begin
      mpie_q   <= mie_q;
      mie_q    <= 1'b0;
      mepc_q   <= epc_i;
      mcause_q <= cause_i;
    end else if (mret_i) begin
      mie_q    <= mpie_q;
      mpie_q   <= 1'b1;
    end else if (we_i) begin
      case (addr_i)
        `CSR_MSTATUS: begin
          mie_q  <= wval[3];
          mpie_q <= wval[7];
        end
        `CSR_MIE:    mtie_q   <= wval[7];
        `CSR_MTVEC:  mtvec_q  <= wval[31:2];
        `CSR_MEPC:   mepc_q   <= wval[31:2];
        `CSR_MCAUSE: mcause_q <= wval;
        default: ;
      endcase
    end
  end

  assign irq_pending_o = mie_q & mtie_q & irq_timer_i;
  assign mtvec_o       = {mtvec_q, 2'b00};
  assign mepc_o        = {mepc_q, 2'b00};

endmodule // csr

`endif
`default_nettype wire
