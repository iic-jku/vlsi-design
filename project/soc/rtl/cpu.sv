// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: Multi-cycle RV32I CPU with Zicsr and Zmmul, in the style of the
// Embedded Processor Lab of JMU Wuerzburg. The 32 registers live in the top 32
// words of the SRAM (0x0F80 to 0x0FFF), so the CPU reads rs1 and rs2 and writes rd
// over the bus. One instruction passes fetch, two register reads, decode, execute,
// an optional memory access and write-back: 7 cycles, a load 9 and a store 8.
// Interrupts are taken between two instructions.
//
// The bus has a fixed latency: a request in one cycle returns its read data in
// the next. Misaligned loads and stores trap, misaligned jump targets do not.

`default_nettype none
`ifndef __CPU__
`define __CPU__

module cpu (
  input  logic        clk_i,
  input  logic        rst_ni,       // asynchronous, active low

  output logic        bus_req_o,
  output logic        bus_we_o,
  output logic [31:0] bus_addr_o,
  output logic [31:0] bus_wdata_o,
  output logic [ 3:0] bus_be_o,     // byte enables of a write
  input  logic [31:0] bus_rdata_i,

  input  logic        irq_timer_i
);

  typedef enum logic [3:0] {
    S_FETCH, S_LATCH, S_RS1, S_RS2, S_DECODE, S_EXECUTE, S_MEM, S_LOAD, S_WRITEBACK
  } state_t;

  // fsm_encoding none keeps the encoding as written. Otherwise the fsm pass of the synthesis
  // re-encodes the state, and EQY can no longer pair its flip-flops in RTL and netlist.
  (* fsm_encoding = "none" *) state_t state_q;
  logic [31:0] pc_q, next_pc_q, instr_q, rs1_q, rs2_q, imm_q, result_q;

  // Instruction fields
  logic [6:0] opcode, funct7;
  logic [4:0] rd, rs1, rs2;
  logic [2:0] funct3;
  assign opcode = instr_q[6:0];
  assign rd     = instr_q[11:7];
  assign funct3 = instr_q[14:12];
  assign rs1    = instr_q[19:15];
  assign rs2    = instr_q[24:20];
  assign funct7 = instr_q[31:25];

  logic is_load, is_store, is_jal, is_jalr, is_branch, is_system, is_csr, is_mret;
  assign is_load   = opcode == `OP_LOAD;
  assign is_store  = opcode == `OP_STORE;
  assign is_jal    = opcode == `OP_JAL;
  assign is_jalr   = opcode == `OP_JALR;
  assign is_branch = opcode == `OP_BRANCH;
  assign is_system = opcode == `OP_SYSTEM;
  assign is_csr    = is_system && funct3 != 3'b000;
  assign is_mret   = is_system && funct3 == 3'b000;

  // Immediate of each format
  logic [31:0] imm;
  always_comb begin
    case (opcode)
      `OP_STORE:            imm = {{20{instr_q[31]}}, instr_q[31:25], instr_q[11:7]};
      `OP_BRANCH:           imm = {{19{instr_q[31]}}, instr_q[31], instr_q[7], instr_q[30:25], instr_q[11:8], 1'b0};
      `OP_LUI, `OP_AUIPC:   imm = {instr_q[31:12], 12'b0};
      `OP_JAL:              imm = {{11{instr_q[31]}}, instr_q[31], instr_q[19:12], instr_q[20], instr_q[30:21], 1'b0};
      default:              imm = {{20{instr_q[31]}}, instr_q[31:20]};
    endcase
  end

  // Registers in the SRAM: word address {REG_BASE_HI, register number}, x0 is never read or written
  logic [31:0] rs1_addr, rs2_addr, rd_addr;
  assign rs1_addr = {20'd0, `REG_BASE_HI, rs1, 2'b00};
  assign rs2_addr = {20'd0, `REG_BASE_HI, rs2, 2'b00};
  assign rd_addr  = {20'd0, `REG_BASE_HI, rd, 2'b00};

  // ALU, its operand b is the immediate except for register-register operations and branches
  logic        imm_as_b;
  logic [31:0] alu_result;
  logic        alu_taken, alu_illegal;
  assign imm_as_b = !(opcode == `OP_OP || is_branch);

  alu alu_0 (
    .a_i       (opcode == `OP_AUIPC ? pc_q : rs1_q),
    .b_i       (imm_as_b ? imm_q : rs2_q),
    .funct7_i  (funct7),
    .funct3_i  (funct3),
    .opcode_i  (opcode),
    .result_o  (alu_result),
    .taken_o   (alu_taken),
    .illegal_o (alu_illegal)
  );

  // CSRs
  logic        trap, irq_pending;
  logic [31:0] trap_cause, csr_rdata, mtvec, mepc;
  csr csr_0 (
    .clk_i         (clk_i),
    .rst_ni        (rst_ni),
    .addr_i        (instr_q[31:20]),
    .rdata_o       (csr_rdata),
    .we_i          (state_q == S_WRITEBACK && is_csr && (funct3[1:0] == 2'b01 || rs1 != 5'd0)),
    .op_i          (funct3[1:0]),
    .wdata_i       (rs1_q),
    .trap_i        (trap),
    .cause_i       (trap_cause),
    .epc_i         (pc_q[31:2]),           // the interrupted or the trapping instruction
    .mret_i        (state_q == S_WRITEBACK && is_mret),
    .irq_timer_i   (irq_timer_i),
    .irq_pending_o (irq_pending),
    .mtvec_o       (mtvec),
    .mepc_o        (mepc)
  );

  // Loads and stores: byte lanes of the address, misaligned accesses trap
  logic [1:0] ofs;
  logic       misaligned;
  assign ofs        = alu_result[1:0];
  assign misaligned = (funct3[1:0] == 2'b01 && ofs[0]) || (funct3[1:0] == 2'b10 && ofs != 2'b00);

  logic [15:0] load_half;
  logic [ 7:0] load_byte;
  logic [31:0] load_data;
  assign load_half = result_q[1] ? bus_rdata_i[31:16] : bus_rdata_i[15:0];
  assign load_byte = result_q[0] ? load_half[15:8] : load_half[7:0];
  always_comb begin
    case (funct3)
      3'b000:  load_data = {{24{load_byte[7]}}, load_byte};     // lb
      3'b001:  load_data = {{16{load_half[15]}}, load_half};    // lh
      3'b100:  load_data = {24'b0, load_byte};                  // lbu
      3'b101:  load_data = {16'b0, load_half};                  // lhu
      default: load_data = bus_rdata_i;                         // lw
    endcase
  end

  // Write data and byte lanes: a store in S_MEM, the register rd in S_WRITEBACK
  always_comb begin
    if (state_q == S_WRITEBACK) begin
      bus_wdata_o = result_q;
      bus_be_o    = 4'b1111;
    end else begin
      case (funct3[1:0])
        2'b00:   begin bus_wdata_o = {4{rs2_q[7:0]}};  bus_be_o = 4'b0001 << result_q[1:0]; end
        2'b01:   begin bus_wdata_o = {2{rs2_q[15:0]}}; bus_be_o = result_q[1] ? 4'b1100 : 4'b0011; end
        default: begin bus_wdata_o = rs2_q;            bus_be_o = 4'b1111; end
      endcase
    end
  end

  logic reg_write, reg_we;
  assign reg_write = !(is_store || is_branch || is_mret || opcode == `OP_FENCE);
  assign reg_we    = state_q == S_WRITEBACK && reg_write && rd != 5'd0;

  always_comb begin
    case (state_q)
      S_FETCH:     bus_req_o = !irq_pending;
      S_RS1:       bus_req_o = rs1 != 5'd0;
      S_RS2:       bus_req_o = rs2 != 5'd0;
      S_MEM:       bus_req_o = 1'b1;
      S_WRITEBACK: bus_req_o = reg_we;
      default:     bus_req_o = 1'b0;
    endcase
  end

  always_comb begin
    case (state_q)
      S_RS1:       bus_addr_o = rs1_addr;
      S_RS2:       bus_addr_o = rs2_addr;
      S_MEM:       bus_addr_o = result_q;
      S_WRITEBACK: bus_addr_o = rd_addr;
      default:     bus_addr_o = pc_q;
    endcase
  end

  assign bus_we_o = (state_q == S_MEM && is_store) || reg_we;

  // Traps: an illegal or misaligned instruction in execute, an interrupt before a fetch
  always_comb begin
    trap       = 1'b0;
    trap_cause = 32'd2;                                   // illegal instruction
    if (state_q == S_FETCH && irq_pending) begin
      trap       = 1'b1;
      trap_cause = 32'h8000_0007;                         // machine timer interrupt
    end else if (state_q == S_EXECUTE) begin
      if (alu_illegal) begin
        trap = 1'b1;
      end else if ((is_load || is_store) && misaligned) begin
        trap       = 1'b1;
        trap_cause = is_store ? 32'd6 : 32'd4;            // store or load address misaligned
      end
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      state_q   <= S_FETCH;
      pc_q      <= '0;
      next_pc_q <= '0;
      instr_q   <= '0;
      rs1_q     <= '0;
      rs2_q     <= '0;
      imm_q     <= '0;
      result_q  <= '0;
    end else begin
      case (state_q)
        S_FETCH: begin
          if (irq_pending) pc_q <= mtvec;
          else             state_q <= S_LATCH;
        end

        S_LATCH: begin
          instr_q <= bus_rdata_i;
          state_q <= S_RS1;
        end

        S_RS1: state_q <= S_RS2;

        S_RS2: begin
          rs1_q   <= (rs1 == 5'd0) ? 32'd0 : bus_rdata_i;
          imm_q   <= imm;
          state_q <= S_DECODE;
        end

        S_DECODE: begin
          rs2_q   <= (rs2 == 5'd0) ? 32'd0 : bus_rdata_i;
          state_q <= S_EXECUTE;
        end

        S_EXECUTE: begin
          if (is_jal || is_jalr) result_q <= pc_q + 32'd4;
          else if (is_csr)       result_q <= csr_rdata;
          else                   result_q <= alu_result;

          if (is_jal || (is_branch && alu_taken)) next_pc_q <= pc_q + imm_q;
          else if (is_jalr)                       next_pc_q <= alu_result;
          else if (is_mret)                       next_pc_q <= mepc;
          else                                    next_pc_q <= pc_q + 32'd4;

          if (trap) begin
            pc_q    <= mtvec;
            state_q <= S_FETCH;
          end else if (is_load || is_store)  state_q <= S_MEM;
          else                               state_q <= S_WRITEBACK;
        end

        S_MEM: begin
          if (is_load) state_q <= S_LOAD;
          else         state_q <= S_WRITEBACK;
        end

        S_LOAD: begin
          result_q <= load_data;
          state_q  <= S_WRITEBACK;
        end

        S_WRITEBACK: begin
          pc_q    <= next_pc_q;
          state_q <= S_FETCH;
        end

        default: state_q <= S_FETCH;
      endcase
    end
  end

endmodule // cpu

`endif
`default_nettype wire
