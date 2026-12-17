`timescale 1ns / 1ps
`default_nettype none

module trv20_cpu (
    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF s_axi_dbg, ASSOCIATED_RESET ap_rst_n" *)
    input  wire        ap_clk,
    input  wire        ap_rst_n,
    input  wire [6:0]  s_axi_dbg_AWADDR,  input  wire s_axi_dbg_AWVALID, output reg  s_axi_dbg_AWREADY,
    input  wire [31:0] s_axi_dbg_WDATA,   input  wire [3:0] s_axi_dbg_WSTRB, input wire s_axi_dbg_WVALID, output reg s_axi_dbg_WREADY,
    output wire [1:0]  s_axi_dbg_BRESP,   output reg  s_axi_dbg_BVALID,  input  wire s_axi_dbg_BREADY,
    input  wire [6:0]  s_axi_dbg_ARADDR,  input  wire s_axi_dbg_ARVALID, output reg  s_axi_dbg_ARREADY,
    output reg  [31:0] s_axi_dbg_RDATA,   output wire [1:0] s_axi_dbg_RRESP, output reg s_axi_dbg_RVALID, input wire s_axi_dbg_RREADY,
    output reg  [39:0] tbus_out,
    input  wire [39:0] tbus_in,
    input  wire [3:0]  tbus_err,
    output reg         tbus_as,
    output reg         tbus_we,
    output reg         tbus_valid,
    input  wire        tbus_ready,
    output wire [4:0]  led_pos,
    output wire [4:0]  led_neg
);
    assign s_axi_dbg_BRESP = 2'b00; assign s_axi_dbg_RRESP = 2'b00;
    localparam [39:0] W20_ZERO = 40'h55_5555_5555;

    function signed [5:0] t3_val(input [5:0] t3);
        reg signed [5:0] d0, d1, d2;
        begin
            d0 = (t3[1:0]==2'b10)?6'sd1:((t3[1:0]==2'b00)?-6'sd1:6'sd0);
            d1 = (t3[3:2]==2'b10)?6'sd3:((t3[3:2]==2'b00)?-6'sd3:6'sd0);
            d2 = (t3[5:4]==2'b10)?6'sd9:((t3[5:4]==2'b00)?-6'sd9:6'sd0);
            t3_val = d0 + d1 + d2;
        end
    endfunction

    reg [39:0] regs [0:26];
    reg [39:0] cstack [0:7];
    reg [39:0] pc, s_base, ir, m_addr, m_wdata, reg_wdata_w20;
    reg [9:0]  led_tryte;
    reg [2:0]  sp_link, st;
    reg [1:0]  omega;
    reg        slot, running, halted, fault, mem_is_w, mem_is_io;
    reg [4:0]  lat_rd;
    reg [7:0]  dbg_cmd, dbg_reg_idx;
    reg [31:0] dbg_reg_wdata;
    reg        dbg_pulse;

    assign led_pos = {led_tryte[9], led_tryte[7], led_tryte[5], led_tryte[3], led_tryte[1]};
    assign led_neg = {~led_tryte[9]&~led_tryte[8], ~led_tryte[7]&~led_tryte[6], ~led_tryte[5]&~led_tryte[4], ~led_tryte[3]&~led_tryte[2], ~led_tryte[1]&~led_tryte[0]};
    wire [1:0]  fmt = (ir[39:38]==2'b10) ? 2'b10 : ((ir[39:38]==2'b01) ? 2'b01 : 2'b00);
    wire [17:0] sl  = slot ? ir[37:20] : ir[17:0];
    wire signed [5:0] op    = (fmt==2'b10) ? t3_val(ir[37:32]) : ((fmt==2'b00) ? t3_val(sl[17:12]) : t3_val(sl[7:2]));
    wire signed [5:0] rd_s  = (fmt==2'b10) ? (t3_val(ir[31:26])+6'sd13) : ((fmt==2'b00) ? (t3_val(sl[11:6])+6'sd13) : 6'sd1);
    wire signed [5:0] rs1_s = (fmt==2'b10) ? (t3_val(ir[25:20])+6'sd13) : rd_s;
    wire signed [5:0] rs2_s = (fmt==2'b10) ? (t3_val(ir[19:14])+6'sd13) : ((fmt==2'b00) ? (t3_val(sl[5:0])+6'sd13) : 6'sd1);
    wire [4:0] rd = rd_s[4:0], rs1 = rs1_s[4:0], rs2 = rs2_s[4:0];
    wire signed [5:0] funct = (fmt==2'b10) ? t3_val(ir[13:8]) : 6'sd0;
    wire [39:0] v1 = (rs1 == 5'd0) ? W20_ZERO : regs[rs1];
    wire [39:0] v2 = (rs2 == 5'd0) ? W20_ZERO : regs[rs2];
    wire [39:0] imm20 = {20'h55555, ir[19:0]};
    wire [39:0] imm6  = {34'h1_5555_5555, sl[5:0]};
    wire [39:0] off7  = {26'h155_5555, ir[19:6]};
    wire [39:0] off5n = {30'h1555_5555, ir[19:10]};
    wire [39:0] off5p = {30'h1555_5555, ir[9:0]};

    wire signed [31:0] s_pc, s_v1, s_v2, s_imm, s_o7, s_o5n, s_o5p;
    wire [31:0] u_pc; trv20_uword20_to_u32 u_c_pc (.w20(pc), .val(u_pc)); assign s_pc = $signed(u_pc);
    trv20_word20_to_s32 u_c_v1 (.w20(v1), .val(s_v1));
    trv20_word20_to_s32 u_c_v2 (.w20(v2), .val(s_v2));
    trv20_word20_to_s32 u_c_im (.w20((fmt==2'b00)?imm6:imm20), .val(s_imm));
    trv20_word20_to_s32 u_c_o7 (.w20(off7), .val(s_o7));
    trv20_word20_to_s32 u_c_on (.w20(off5n), .val(s_o5n));
    trv20_word20_to_s32 u_c_op (.w20(off5p), .val(s_o5p));

    wire [2:0] bit_op = (fmt==2'b00 && op==-6'sd3) ? 3'd3 : ((fmt==2'b00 && op==-6'sd5) ? 3'd4 : ((fmt==2'b00 && op==-6'sd4) ? 3'd5 :
                        (op==-6'sd13 && funct==6'sd2) ? 3'd0 : (op==-6'sd13 && funct==6'sd3) ? 3'd1 : (op==-6'sd13 && funct==6'sd4) ? 3'd2 :
                        (op==-6'sd13 && funct==6'sd5) ? 3'd4 : (op==-6'sd13 && funct==6'sd6) ? 3'd5 : (op==-6'sd10 && funct==6'sd1) ? 3'd4 : 3'd5));
    wire signed [5:0] sh_raw = (fmt==2'b00) ? t3_val(sl[5:0]) : ((op==-6'sd10) ? s_imm[5:0] : s_v2[5:0]);
    wire [4:0] sh_mag = (sh_raw < 0) ? (-sh_raw[4:0]) : sh_raw[4:0];
    wire [2:0] bit_op_eff = ((bit_op==3'd4 || bit_op==3'd5) && sh_raw < 0) ? ((bit_op==3'd4)?3'd5:3'd4) : bit_op;

    wire [39:0] bit_res, alu_w20, pc_next_w20, ea_w20, io_addr_w20, io_wdata_w20;
    wire [1:0]  bit_omega, alu_omega;
    trv20_bitwise_alu u_balu (.a(v1), .b(v2), .op(bit_op_eff), .shamt(sh_mag), .res(bit_res), .omega(bit_omega));

    wire signed [31:0] s_alu_res = (fmt==2'b00 && op==-6'sd13) ? s_v2 : (fmt==2'b00 && op==-6'sd11) ? (s_v1 - s_v2) :
                                   (fmt==2'b00 && (op==-6'sd12 || op==-6'sd10)) ? (s_v1 + ((op==-6'sd10)?s_imm:s_v2)) :
                                   (fmt==2'b00 && op==-6'sd9) ? s_imm : (fmt==2'b10 && op==-6'sd13 && funct==6'sd1) ? (s_v1 - s_v2) :
                                   (fmt==2'b10 && op==-6'sd13 && funct==-6'sd1) ? (s_v1 * s_v2) : (fmt==2'b10 && op==-6'sd13) ? (s_v1 + s_v2) :
                                   (fmt==2'b10 && (op==-6'sd4 || op==-6'sd3)) ? (s_pc + 32'sd1) : (s_v1 + s_imm);
    trv20_s32_to_word20 u_s2w_alu (.val(s_alu_res), .w20(alu_w20));
    trv20_u32_to_uword20 u_s2w_ea (.val(s_v1 + s_imm), .w20(ea_w20));
    trv20_tryte_unpack  u_io_adr  (.u32((s_v1 + s_imm) <<< 2), .w20(io_addr_w20));
    trv20_tryte_unpack  u_io_wdt  (.u32(s_v2), .w20(io_wdata_w20));
    wire [31:0] io_rdata_u32; wire [39:0] io_rdata_w20;
    trv20_tryte_pack    u_io_rdp  (.w20(tbus_in), .u32(io_rdata_u32));
    trv20_s32_to_word20 u_io_rdw  (.val(io_rdata_u32), .w20(io_rdata_w20));
    wire is_bit_op = (fmt==2'b00 && (op==-6'sd5 || op==-6'sd4 || op==-6'sd3)) ||
                     (fmt==2'b10 && ((op==-6'sd13 && funct>=6'sd2) || (op==-6'sd10 && (funct==6'sd1 || funct==6'sd2))));
    wire [39:0] wb_val = (fmt==2'b10 && (op==-6'sd6 || op==-6'sd5)) ? ((op==-6'sd6)?(pc + {ir[19:0], 20'h55555}):{ir[19:0], 20'h55555}) :
                         (is_bit_op ? bit_res : alu_w20);
    wire br_eq = (s_v1 == s_v2), br_lt = (s_v1 < s_v2);
    wire br_taken = (fmt==2'b10 && op==6'sd1 && ((funct==6'sd0 && br_eq) || (funct!=6'sd0 && !br_eq))) ||
                    (fmt==2'b10 && op==6'sd2 && ((funct==-6'sd1 && br_lt) || (funct!=6'sd1 && !br_lt)));
    wire signed [31:0] s_pc_next = (fmt==2'b10 && op==-6'sd4) ? (s_pc + s_imm) : (fmt==2'b10 && op==-6'sd3) ? (s_v1 + s_imm) :
                                   (fmt==2'b00 && (op==6'sd6 || op==6'sd10)) ? s_v1 : br_taken ? (s_pc + s_o7) :
                                   (fmt==2'b10 && op==6'sd3 && s_v1 < 0) ? (s_pc + s_o5n) : (fmt==2'b10 && op==6'sd3 && s_v1 > 0) ? (s_pc + s_o5p) :
                                   (fmt==2'b10 || slot) ? (s_pc + 32'sd1) : s_pc;
    trv20_u32_to_uword20 u_s2w_pc (.val(s_pc_next), .w20(pc_next_w20));

    wire [31:0] dbg_pc_u32, dbg_rdata_u32;
    trv20_tryte_pack u_pk_pc (.w20(pc), .u32(dbg_pc_u32));
    trv20_tryte_pack u_pk_rg (.w20((dbg_reg_idx < 5'd27) ? regs[dbg_reg_idx] : W20_ZERO), .u32(dbg_rdata_u32));
    wire [39:0] dbg_wdata_w20;
    trv20_tryte_unpack u_up_rg (.u32(dbg_reg_wdata), .w20(dbg_wdata_w20));

    localparam [2:0] ST_IDLE=0, ST_FA=1, ST_FD=2, ST_EX=3, ST_MA=4, ST_MD=5;
    integer k;
    always @(posedge ap_clk or negedge ap_rst_n) begin
        if (!ap_rst_n) begin
            st<=ST_IDLE; pc<=40'd0; slot<=0; running<=0; halted<=0; fault<=0; omega<=2'b01; led_tryte<=10'h155;
            tbus_valid<=0; tbus_as<=0; tbus_we<=0; tbus_out<=W20_ZERO; sp_link<=0;
            for (k=0; k<27; k=k+1) regs[k]<=W20_ZERO;
        end else begin
            if (dbg_pulse && dbg_cmd==8'd4) begin pc<=40'd0; slot<=0; running<=0; halted<=0; fault<=0; for (k=0; k<27; k=k+1) regs[k]<=W20_ZERO; st<=ST_IDLE; end
            if (dbg_pulse && dbg_cmd==8'd1) running <= 1;
            if (dbg_pulse && dbg_cmd==8'd2) running <= 0;
            if (dbg_pulse && dbg_cmd==8'd6 && dbg_reg_idx>=5'd1 && dbg_reg_idx<5'd27) regs[dbg_reg_idx] <= dbg_wdata_w20;
            case (st)
                ST_IDLE: if ((running || (dbg_pulse && dbg_cmd==8'd3)) && !halted) begin tbus_out<=pc; tbus_as<=1; tbus_we<=0; tbus_valid<=1; st<=ST_FA; end
                ST_FA: if (tbus_ready) begin if (|tbus_err) begin tbus_valid<=0; tbus_as<=0; fault<=1; halted<=1; running<=0; st<=ST_IDLE; end else begin tbus_out<=W20_ZERO; tbus_as<=0; st<=ST_FD; end end
                ST_FD: if (tbus_ready) begin tbus_valid<=0; if (|tbus_err) begin fault<=1; halted<=1; running<=0; st<=ST_IDLE; end else begin ir<=tbus_in; st<=ST_EX; end end
                ST_EX: begin
                    if ((fmt==2'b10 && op==6'sd13) || (fmt==2'b01 && op==6'sd13)) begin halted<=1; running<=0; st<=ST_IDLE; end
                    else if ((fmt==2'b10 && (op==-6'sd8 || op==-6'sd7 || op==-6'sd2 || op==-6'sd1)) || (fmt==2'b00 && (op==-6'sd2 || op==-6'sd1))) begin
                        mem_is_io <= (fmt==2'b10 && (op==-6'sd2 || op==-6'sd1));
                        mem_is_w  <= (fmt==2'b10 && (op==-6'sd7 || op==-6'sd1)) || (fmt==2'b00 && op==-6'sd2);
                        lat_rd    <= rd;
                        m_addr    <= (fmt==2'b00 && op==-6'sd2) ? (regs[7] - 40'd1) : ((fmt==2'b00 && op==-6'sd1) ? regs[7] : ((fmt==2'b10 && (op==-6'sd2 || op==-6'sd1)) ? io_addr_w20 : ea_w20));
                        m_wdata   <= (fmt==2'b00 && op==-6'sd2) ? v1 : ((fmt==2'b10 && op==-6'sd1) ? io_wdata_w20 : v2);
                        if (fmt==2'b10 && op==-6'sd1 && (s_v1 + s_imm) == 32'h00004000) led_tryte <= v2[9:0];
                        if (fmt==2'b00 && op==-6'sd2) regs[7] <= regs[7] - 40'd1;
                        if (fmt==2'b00 && op==-6'sd1) regs[7] <= regs[7] + 40'd1;
                        tbus_out  <= (fmt==2'b10 && (op==-6'sd2 || op==-6'sd1)) ? io_addr_w20 : ea_w20;
                        tbus_as   <= 1; tbus_we <= ((fmt==2'b10 && (op==-6'sd7 || op==-6'sd1)) || (fmt==2'b00 && op==-6'sd2)); tbus_valid <= 1; st <= ST_MA;
                    end else begin
                        if (rd!=5'd0 && ((fmt==2'b10 && (op==-6'sd13||op==-6'sd10||op==-6'sd6||op==-6'sd5||op==-6'sd4||op==-6'sd3)) || (fmt==2'b00 && (op<=-6'sd3 || op==6'sd6)))) begin
                            regs[rd] <= wb_val; omega <= bit_omega;
                        end
                        if (fmt==2'b00 && op==6'sd6) regs[6] <= pc + 40'd1;
                        pc <= pc_next_w20; slot <= (fmt==2'b10 || br_taken || (fmt==2'b00 && (op==6'sd6 || op==6'sd10))) ? 1'b0 : ~slot; st <= ST_IDLE;
                    end
                end
                ST_MA: if (tbus_ready) begin tbus_out<=m_wdata; tbus_as<=0; st<=ST_MD; end
                ST_MD: if (tbus_ready) begin
                    tbus_valid<=0;
                    if (!mem_is_w && lat_rd!=5'd0) regs[lat_rd] <= mem_is_io ? io_rdata_w20 : tbus_in;
                    pc <= pc_next_w20; slot <= (fmt==2'b10) ? 1'b0 : ~slot; st <= ST_IDLE;
                end
                default: st <= ST_IDLE;
            endcase
        end
    end

    always @(posedge ap_clk or negedge ap_rst_n) begin
        if (!ap_rst_n) begin
            s_axi_dbg_AWREADY<=0; s_axi_dbg_WREADY<=0; s_axi_dbg_BVALID<=0; s_axi_dbg_ARREADY<=0; s_axi_dbg_RVALID<=0;
            dbg_cmd<=0; dbg_reg_idx<=0; dbg_reg_wdata<=0; dbg_pulse<=0;
        end else begin
            dbg_pulse <= 0;
            s_axi_dbg_AWREADY <= (!s_axi_dbg_AWREADY && s_axi_dbg_AWVALID && s_axi_dbg_WVALID);
            s_axi_dbg_WREADY  <= (!s_axi_dbg_WREADY  && s_axi_dbg_AWVALID && s_axi_dbg_WVALID);
            if (s_axi_dbg_AWREADY && s_axi_dbg_WREADY) begin
                s_axi_dbg_BVALID <= 1;
                case (s_axi_dbg_AWADDR)
                    7'h00: if (s_axi_dbg_WDATA[0]) dbg_pulse <= 1;
                    7'h10: dbg_cmd <= s_axi_dbg_WDATA[7:0];
                    7'h18: dbg_reg_idx <= s_axi_dbg_WDATA[7:0];
                    7'h20: dbg_reg_wdata <= s_axi_dbg_WDATA;
                    default: ;
                endcase
            end else if (s_axi_dbg_BVALID && s_axi_dbg_BREADY) s_axi_dbg_BVALID <= 0;
            s_axi_dbg_ARREADY <= (!s_axi_dbg_ARREADY && s_axi_dbg_ARVALID);
            if (s_axi_dbg_ARREADY) begin
                s_axi_dbg_RVALID <= 1;
                case (s_axi_dbg_ARADDR)
                    7'h28: s_axi_dbg_RDATA <= dbg_rdata_u32;
                    7'h38: s_axi_dbg_RDATA <= dbg_pc_u32;
                    7'h48: s_axi_dbg_RDATA <= {27'd0, omega, slot, fault, halted};
                    default: s_axi_dbg_RDATA <= 32'd0;
                endcase
            end else if (s_axi_dbg_RVALID && s_axi_dbg_RREADY) s_axi_dbg_RVALID <= 0;
        end
    end
endmodule
`default_nettype wire
