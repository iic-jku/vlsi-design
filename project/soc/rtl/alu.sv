// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: ALU and instruction decoder of the CPU. It computes the result
// of every instruction and flags every instruction it does not know as illegal.

`default_nettype none
`ifndef __ALU__
`define __ALU__

module alu (
  input  logic [31:0] a_i,       // rs1, or the PC for auipc
  input  logic [31:0] b_i,       // rs2, or the immediate
  input  logic [ 6:0] funct7_i,
  input  logic [ 2:0] funct3_i,
  input  logic [ 6:0] opcode_i,

  output logic [31:0] result_o,
  output logic        taken_o,    // branch condition
  output logic        illegal_o
);

  // Bits [31:25] of an I-type instruction, which belong to the immediate
  localparam logic [6:0] DONT_CARES = 7'b???????;

  logic signed [31:0] a_s, b_s;
  assign a_s = a_i;
  assign b_s = b_i;

  // mul, mulh, mulhsu, mulhu: the operands extended by their sign or by 0
  logic signed [32:0] a_mul, b_mul;
  /* verilator lint_off UNUSEDSIGNAL */
  logic signed [65:0] product;
  /* verilator lint_on UNUSEDSIGNAL */
  assign a_mul   = {(funct3_i == 3'b001 || funct3_i == 3'b010) & a_i[31], a_i};
  assign b_mul   = {(funct3_i == 3'b001) & b_i[31], b_i};
  assign product = a_mul * b_mul;

  always_comb begin
    result_o  = '0;
    taken_o   = 1'b0;
    illegal_o = 1'b0;

    // An I-type instruction has no funct7, its bits [31:25] belong to the immediate
    casez ({funct7_i, funct3_i, opcode_i})
      {7'b0000000, 3'b000, `OP_OP},
      {DONT_CARES, 3'b000, `OP_IMM}: result_o = a_i + b_i;

      {7'b0100000, 3'b000, `OP_OP}:  result_o = a_i - b_i;

      {7'b0000000, 3'b001, `OP_OP},
      {7'b0000000, 3'b001, `OP_IMM}: result_o = a_i * (32'd1 << b_i[4:0]);

      {7'b0000000, 3'b010, `OP_OP},
      {DONT_CARES, 3'b010, `OP_IMM}: result_o = {31'b0, a_s < b_s};

      {7'b0000000, 3'b011, `OP_OP},
      {DONT_CARES, 3'b011, `OP_IMM}: result_o = {31'b0, a_i < b_i};

      {7'b0000000, 3'b100, `OP_OP},
      {DONT_CARES, 3'b100, `OP_IMM}: result_o = a_i ^ b_i;

      {7'b0000000, 3'b101, `OP_OP},
      {7'b0000000, 3'b101, `OP_IMM}: result_o = a_i >> b_i[4:0];

      {7'b0100000, 3'b101, `OP_OP},
      {7'b0100000, 3'b101, `OP_IMM}: result_o = a_s >>> b_i[4:0];

      {7'b0000000, 3'b110, `OP_OP},
      {DONT_CARES, 3'b110, `OP_IMM}: result_o = a_i | b_i;

      {7'b0000000, 3'b111, `OP_OP},
      {DONT_CARES, 3'b111, `OP_IMM}: result_o = a_i & b_i;

      {7'b0000001, 3'b000, `OP_OP}:  result_o = product[31:0];
      {7'b0000001, 3'b001, `OP_OP},
      {7'b0000001, 3'b010, `OP_OP},
      {7'b0000001, 3'b011, `OP_OP}:  result_o = product[63:32];

      {DONT_CARES, 3'b???, `OP_LUI}:   result_o = b_i;
      {DONT_CARES, 3'b???, `OP_AUIPC}: result_o = a_i + b_i;

      // Address of a load or a store
      {DONT_CARES, 3'b000, `OP_LOAD},
      {DONT_CARES, 3'b001, `OP_LOAD},
      {DONT_CARES, 3'b010, `OP_LOAD},
      {DONT_CARES, 3'b100, `OP_LOAD},
      {DONT_CARES, 3'b101, `OP_LOAD},
      {DONT_CARES, 3'b000, `OP_STORE},
      {DONT_CARES, 3'b001, `OP_STORE},
      {DONT_CARES, 3'b010, `OP_STORE}: result_o = a_i + b_i;

      // Jump targets: the CPU computes the link address pc + 4
      {DONT_CARES, 3'b???, `OP_JAL}:   ;
      {DONT_CARES, 3'b000, `OP_JALR}:  result_o = (a_i + b_i) & ~32'd1;

      {DONT_CARES, 3'b000, `OP_BRANCH}: taken_o = a_i == b_i;
      {DONT_CARES, 3'b001, `OP_BRANCH}: taken_o = a_i != b_i;
      {DONT_CARES, 3'b100, `OP_BRANCH}: taken_o = a_s <  b_s;
      {DONT_CARES, 3'b101, `OP_BRANCH}: taken_o = a_s >= b_s;
      {DONT_CARES, 3'b110, `OP_BRANCH}: taken_o = a_i <  b_i;
      {DONT_CARES, 3'b111, `OP_BRANCH}: taken_o = a_i >= b_i;

      // fence and fence.i: a single bus without caches has nothing to order
      {DONT_CARES, 3'b000, `OP_FENCE},
      {DONT_CARES, 3'b001, `OP_FENCE}: ;

      // mret, and csrrw, csrrs, csrrc: the CSR unit computes the result
      {7'b0011000, 3'b000, `OP_SYSTEM},
      {DONT_CARES, 3'b001, `OP_SYSTEM},
      {DONT_CARES, 3'b010, `OP_SYSTEM},
      {DONT_CARES, 3'b011, `OP_SYSTEM}: ;

      default: illegal_o = 1'b1;
    endcase
  end

endmodule // alu

`endif
`default_nettype wire
