/**
 * @file trv20_cpu.v
 * @brief Процессорное ядро ЭВМ Сетунь TRV20 с раздельными многотактовыми сумматорами ALU и PC.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Троичное процессорное ядро TRV20 (20-тритная ISA, T-Bus-20, AXI4-Lite Debug). */
module trv20_cpu (
    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF s_axi_dbg, ASSOCIATED_RESET ap_rst_n" *)
    input  wire        ap_clk,            ///< Системный тактовый сигнал
    input  wire        ap_rst_n,          ///< Асинхронный сброс активным низким уровнем
    input  wire [6:0]  s_axi_dbg_AWADDR,  ///< AXI4-Lite Debug: адрес записи регистра отладки
    input  wire        s_axi_dbg_AWVALID, ///< AXI4-Lite Debug: валидность адреса записи
    output reg         s_axi_dbg_AWREADY, ///< AXI4-Lite Debug: готовность принять адрес записи
    input  wire [31:0] s_axi_dbg_WDATA,   ///< AXI4-Lite Debug: данные записи отладчика
    input  wire [3:0]  s_axi_dbg_WSTRB,   ///< AXI4-Lite Debug: маска байтов записи
    input  wire        s_axi_dbg_WVALID,  ///< AXI4-Lite Debug: валидность данных записи
    output reg         s_axi_dbg_WREADY,  ///< AXI4-Lite Debug: готовность принять данные записи
    output wire [1:0]  s_axi_dbg_BRESP,   ///< AXI4-Lite Debug: статус ответа на запись
    output reg         s_axi_dbg_BVALID,  ///< AXI4-Lite Debug: валидность ответа на запись
    input  wire        s_axi_dbg_BREADY,  ///< AXI4-Lite Debug: готовность отладчика принять ответ
    input  wire [6:0]  s_axi_dbg_ARADDR,  ///< AXI4-Lite Debug: адрес чтения регистра состояния CPU
    input  wire        s_axi_dbg_ARVALID, ///< AXI4-Lite Debug: валидность адреса чтения
    output reg         s_axi_dbg_ARREADY, ///< AXI4-Lite Debug: готовность принять адрес чтения
    output reg  [31:0] s_axi_dbg_RDATA,   ///< AXI4-Lite Debug: прочитанное значение (PC, регистр, статус)
    output wire [1:0]  s_axi_dbg_RRESP,   ///< AXI4-Lite Debug: статус ответа на чтение
    output reg         s_axi_dbg_RVALID,  ///< AXI4-Lite Debug: валидность данных чтения
    input  wire        s_axi_dbg_RREADY,  ///< AXI4-Lite Debug: готовность отладчика принять данные
    output reg  [39:0] tbus_out,          ///< T-Bus-20: выходная шина адреса/данных
    input  wire [39:0] tbus_in,           ///< T-Bus-20: входная шина прочитанных инструкций/данных
    input  wire [3:0]  tbus_err,          ///< T-Bus-20: код ошибки шинной транзакции
    output reg         tbus_as,           ///< T-Bus-20: строб фазы адреса (1 — адрес, 0 — данные)
    output reg         tbus_we,           ///< T-Bus-20: направление обмена (1 — запись, 0 — чтение)
    output reg         tbus_valid,        ///< T-Bus-20: запрос шинной транзакции
    input  wire        tbus_ready,        ///< T-Bus-20: подтверждение завершения фазы шины
    output wire [4:0]  led_pos,           ///< Индикация положительных тритов (+1) на светодиодах
    output wire [4:0]  led_neg            ///< Индикация отрицательных тритов (-1) на светодиодах
);
    assign s_axi_dbg_BRESP = 2'b00;
    assign s_axi_dbg_RRESP = 2'b00;
    localparam [39:0] W20_UZERO = 40'h00_0000_0000; // Беззнаковый ноль адреса (0x00000000 в AXI)
    localparam [39:0] W20_ZERO  = 40'h55_5555_5555; // Симметричный троичный ноль (0 в S)
    localparam [39:0] W20_ONE   = 40'h55_5555_5556; // Симметричная троичная единица (+1 в S)
    localparam [39:0] W20_MONE  = 40'h55_5555_5554; // Симметричная минус единица (-1 в S)

    // Преобразование 3-тритного поля (6 бит) в знаковое число [-13..+13]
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
    reg [39:0] pc, ir, m_wdata;
    reg [9:0]  led_tryte;
    reg [3:0]  st;
    reg [1:0]  omega;
    reg        slot, running, halted, fault, mem_is_w, need_alu_wr;
    reg [4:0]  lat_rd;
    reg [7:0]  dbg_cmd, dbg_reg_idx;
    reg [31:0] dbg_reg_wdata;
    reg        dbg_pulse;

    assign led_pos = {led_tryte[9], led_tryte[7], led_tryte[5], led_tryte[3], led_tryte[1]};
    assign led_neg = {~led_tryte[9]&~led_tryte[8], ~led_tryte[7]&~led_tryte[6], ~led_tryte[5]&~led_tryte[4], ~led_tryte[3]&~led_tryte[2], ~led_tryte[1]&~led_tryte[0]};

    // Декодирование формата команды и полей операндов
    wire [1:0]  fmt = (ir[39:38]==2'b10) ? 2'b10 : ((ir[39:38]==2'b01) ? 2'b01 : 2'b00);
    wire [17:0] sl  = slot ? ir[37:20] : ir[17:0];
    wire signed [5:0] op    = (fmt==2'b10) ? t3_val(ir[37:32]) : ((fmt==2'b00) ? t3_val(sl[17:12]) : t3_val(sl[7:2]));
    wire signed [5:0] rd_s  = (fmt==2'b10) ? (t3_val(ir[31:26])+6'sd13) : ((fmt==2'b00) ? (t3_val(sl[11:6])+6'sd13) : 6'sd1);
    wire signed [5:0] rs1_s = (fmt==2'b10) ? (t3_val(ir[25:20])+6'sd13) : rd_s;
    wire signed [5:0] rs2_s = (fmt==2'b10) ? (t3_val(ir[19:14])+6'sd13) : ((fmt==2'b00) ? (t3_val(sl[5:0])+6'sd13) : 6'sd1);
    wire [4:0] rd = rd_s[4:0], rs1 = rs1_s[4:0], rs2 = rs2_s[4:0];
    wire signed [5:0] funct = (fmt==2'b10) ? ((op==6'sd1 || op==6'sd2) ? t3_val(ir[5:0]) : t3_val(ir[13:8])) : 6'sd0;

    wire [39:0] v1 = (rs1 == 5'd0) ? W20_ZERO : regs[rs1];
    wire [39:0] v2 = (rs2 == 5'd0) ? W20_ZERO : regs[rs2];
    wire [39:0] imm_w = (fmt==2'b00) ? {34'h1_5555_5555, sl[5:0]} : {20'h55555, ir[19:0]};
    wire [39:0] off7  = {26'h155_5555, ir[19:6]};
    wire [39:0] off5n = {30'h1555_5555, ir[19:10]};
    wire [39:0] off5p = {30'h1555_5555, ir[9:0]};
    wire [39:0] up20  = {ir[19:0], 20'h55555};
    // Логическое и сдвиговое АЛУ (потритная логика Клини и сдвиги)
    wire [2:0] bit_op = (fmt==2'b00 && op==-6'sd6) ? 3'd0 : (fmt==2'b00 && op==-6'sd8) ? 3'd1 : (fmt==2'b00 && op==-6'sd7) ? 3'd2 :
                        (fmt==2'b00 && op==-6'sd3) ? 3'd3 : (fmt==2'b00 && op==-6'sd5) ? 3'd4 : (fmt==2'b00 && op==-6'sd4) ? 3'd5 :
                        (op==-6'sd12 && funct==6'sd1) ? 3'd0 : (op==-6'sd12 && funct==-6'sd1) ? 3'd1 : (op==-6'sd12) ? 3'd2 :
                        (op==-6'sd11 && funct==6'sd1) ? 3'd4 : (op==-6'sd11) ? 3'd5 : (op==-6'sd9 && funct==6'sd1) ? 3'd4 : 3'd5;
    wire signed [5:0] sh_raw = (fmt==2'b00) ? t3_val(sl[5:0]) : ((op==-6'sd9) ? t3_val(ir[5:0]) : t3_val(v2[5:0]));
    wire [4:0] sh_mag = (sh_raw < 0) ? (-sh_raw[4:0]) : sh_raw[4:0];
    wire [2:0] bit_op_eff = ((bit_op==3'd4 || bit_op==3'd5) && sh_raw < 0) ? ((bit_op==3'd4)?3'd5:3'd4) : bit_op;
    wire [39:0] bit_res; wire [1:0] bit_omega, v1_omega, mem_in_omega;
    trv20_bitwise_alu u_balu   (.a(v1),      .b(v2),       .op(bit_op_eff), .shamt(sh_mag), .res(bit_res), .omega(bit_omega));
    trv20_bitwise_alu u_v1_om  (.a(v1),      .b(W20_ZERO), .op(3'd2),       .shamt(5'd0),   .res(),        .omega(v1_omega));
    trv20_bitwise_alu u_mem_om (.a(tbus_in), .b(W20_ZERO), .op(3'd2),       .shamt(5'd0),   .res(),        .omega(mem_in_omega));

    // 1. Главный универсальный сумматор (ALU + адрес памяти EA + стек SP)
    reg         alu_start, alu_a_uns, alu_res_uns, alu_sub;
    reg  [39:0] alu_a_in, alu_b_in;
    wire [39:0] alu_sum; wire [1:0] alu_cout, alu_om; wire alu_busy, alu_done;
    trv20_univ_adder #(.WIDTH(20), .CHUNK(5)) u_main_alu (
        .clk(ap_clk), .rst_n(ap_rst_n), .start(alu_start),
        .a(alu_a_in), .b(alu_b_in), .a_uns(alu_a_uns), .b_uns(1'b0), .res_uns(alu_res_uns), .sub(alu_sub),
        .sum(alu_sum), .cout(alu_cout), .omega(alu_om), .busy(alu_busy), .done(alu_done)
    );

    // 2. Независимый универсальный сумматор счётчика команд (PC + 1 и переходы)
    reg         pc_start, pc_a_uns;
    reg  [39:0] pc_a_in, pc_b_in;
    wire [39:0] pc_sum; wire [1:0] pc_cout, pc_om; wire pc_busy, pc_done;
    trv20_univ_adder #(.WIDTH(20), .CHUNK(5)) u_pc_alu (
        .clk(ap_clk), .rst_n(ap_rst_n), .start(pc_start),
        .a(pc_a_in), .b(pc_b_in), .a_uns(pc_a_uns), .b_uns(1'b0), .res_uns(1'b1), .sub(1'b0),
        .sum(pc_sum), .cout(pc_cout), .omega(pc_om), .busy(pc_busy), .done(pc_done)
    );

    // Кодеки упаковки трайтов для отладочного порта CDU (s_axi_dbg)
    wire [31:0] dbg_pc_u32, dbg_rdata_u32; wire [39:0] dbg_wdata_w20;
    trv20_tryte_pack   u_pk_pc (.w20(pc), .u32(dbg_pc_u32));
    trv20_tryte_pack   u_pk_rg (.w20((dbg_reg_idx < 5'd27) ? regs[dbg_reg_idx] : W20_ZERO), .u32(dbg_rdata_u32));
    trv20_tryte_unpack u_up_rg (.u32(dbg_reg_wdata), .w20(dbg_wdata_w20));
    wire is_bit = (fmt==2'b00 && op>=-6'sd8 && op<=-6'sd3) || (fmt==2'b10 && (op==-6'sd12 || op==-6'sd11 || op==-6'sd9));
    wire is_mem = (fmt==2'b10 && (op==-6'sd8 || op==-6'sd7 || op==-6'sd2 || op==-6'sd1)) || (fmt==2'b00 && (op==-6'sd2 || op==-6'sd1));
    wire is_br  = (fmt==2'b10 && (op==6'sd1 || op==6'sd2 || op==6'sd3));
    wire is_jmp = (fmt==2'b10 && (op==-6'sd4 || op==-6'sd3)) || (fmt==2'b00 && (op==6'sd6 || op==6'sd10));
    wire is_imm_alu = (fmt==2'b00 && op==-6'sd10) || (fmt==2'b10 && op==-6'sd10) || (fmt==2'b10 && op==-6'sd6);

    reg [39:0] wb_val_q; reg [4:0] wb_rd_q; reg [1:0] wb_om_q;
    reg wb_we_q, ra_we_q, slot_next_q, main_done_f, pc_done_f;
    localparam [3:0] ST_IDLE=0, ST_FA=1, ST_FD=2, ST_EX=3, ST_WAIT=4, ST_BR=5, ST_WB=6, ST_MA=7, ST_MD=8;
    integer k;

    // Основной конечный автомат цикла выборки, декодирования и параллельного исполнения (ALU + PC)
    always @(posedge ap_clk or negedge ap_rst_n) begin
        if (!ap_rst_n) begin
            st<=ST_IDLE; pc<=W20_UZERO; slot<=0; running<=0; halted<=0; fault<=0; omega<=2'b01; led_tryte<=10'h155;
            tbus_valid<=0; tbus_as<=0; tbus_we<=0; tbus_out<=W20_UZERO; alu_start<=0; pc_start<=0;
            for (k=0; k<27; k=k+1) regs[k]<=W20_ZERO;
        end else begin
            alu_start<=0; pc_start<=0;
            if (dbg_pulse && dbg_cmd==8'd4) begin pc<=W20_UZERO; slot<=0; running<=0; halted<=0; fault<=0; omega<=2'b01; for (k=0; k<27; k=k+1) regs[k]<=W20_ZERO; st<=ST_IDLE; end
            if (dbg_pulse && dbg_cmd==8'd1) running <= 1;
            if (dbg_pulse && dbg_cmd==8'd2) running <= 0;
            if (dbg_pulse && dbg_cmd==8'd6 && dbg_reg_idx>=5'd1 && dbg_reg_idx<5'd27) regs[dbg_reg_idx] <= dbg_wdata_w20;
            case (st)
                ST_IDLE: if ((running || (dbg_pulse && dbg_cmd==8'd3)) && !halted) begin tbus_out<=pc; tbus_as<=1; tbus_we<=0; tbus_valid<=1; st<=ST_FA; end
                ST_FA: if (tbus_ready) begin if (|tbus_err) begin tbus_valid<=0; tbus_as<=0; fault<=1; halted<=1; running<=0; st<=ST_IDLE; end else begin tbus_out<=W20_UZERO; tbus_as<=0; st<=ST_FD; end end
                ST_FD: if (tbus_ready) begin tbus_valid<=0; if (|tbus_err) begin fault<=1; halted<=1; running<=0; st<=ST_IDLE; end else begin ir<=tbus_in; st<=ST_EX; end end
                ST_EX: begin
                    if ((fmt==2'b10 && op==6'sd13) || (fmt==2'b01 && op==6'sd13)) begin halted<=1; running<=0; st<=ST_IDLE; end
                    else begin
                        main_done_f<=0; pc_done_f<=0; alu_start<=1; pc_start<=1;
                        // Настройка главного сумматора (данные, сравнение или беззнаковый адрес EA)
                        alu_a_in <= ((fmt==2'b10 && (op==-6'sd6||op==-6'sd4||op==-6'sd3))) ? pc : ((fmt==2'b00 && (op==-6'sd2||op==-6'sd1)) ? regs[7] : v1);
                        alu_b_in <= ((fmt==2'b00 && op==-6'sd2)||(fmt==2'b10 && (op==-6'sd4||op==-6'sd3))) ? W20_ONE : ((fmt==2'b00 && op==-6'sd1) ? W20_ZERO : (is_imm_alu ? (op==-6'sd6 ? up20 : imm_w) : (is_mem ? imm_w : v2)));
                        alu_a_uns <= (fmt==2'b10 && (op==-6'sd6||op==-6'sd4||op==-6'sd3));
                        alu_res_uns <= is_mem || (fmt==2'b10 && (op==-6'sd4||op==-6'sd3));
                        alu_sub <= (fmt==2'b00 && (op==-6'sd11 || op==-6'sd2)) || (fmt==2'b10 && op==-6'sd13 && funct==6'sd1) || is_br;
                        // Настройка сумматора PC (переход JAL/JALR/JR или шаг PC+1)
                        pc_a_in <= (fmt==2'b10 && op==-6'sd3) ? v1 : ((fmt==2'b00 && (op==6'sd6 || op==6'sd10)) ? v1 : pc);
                        pc_b_in <= (fmt==2'b10 && (op==-6'sd4 || op==-6'sd3)) ? imm_w : ((fmt==2'b00 && (op==6'sd6 || op==6'sd10)) ? W20_ZERO : ((fmt==2'b10 || slot) ? W20_ONE : W20_ZERO));
                        pc_a_uns <= 1'b1;
                        mem_is_w <= (fmt==2'b10 && (op==-6'sd7 || op==-6'sd1)) || (fmt==2'b00 && op==-6'sd2);
                        lat_rd <= rd; m_wdata <= (fmt==2'b00 && op==-6'sd2) ? v1 : ((fmt==2'b10 && op==-6'sd7) ? ((rd==5'd0)?W20_ZERO:regs[rd]) : v2);
                        wb_we_q <= (rd!=5'd0) && !is_mem && !is_br && ((fmt==2'b10 && op<=6'sd0) || (fmt==2'b00 && (op<=-6'sd3 || op==6'sd6)));
                        wb_rd_q <= rd; ra_we_q <= (fmt==2'b00 && op==6'sd6);
                        slot_next_q <= (fmt==2'b10 || is_jmp) ? 1'b0 : ~slot;
                        st <= ST_WAIT;
                    end
                end
                ST_WAIT: begin
                    if (alu_done) main_done_f <= 1;
                    if (pc_done)  pc_done_f   <= 1;
                    if ((alu_done || main_done_f) && (pc_done || pc_done_f)) begin
                        if (is_mem) begin
                            if (fmt==2'b00 && (op==-6'sd2 || op==-6'sd1)) begin
                                alu_a_in<=regs[7]; alu_b_in<=W20_ONE; alu_a_uns<=0; alu_res_uns<=0; alu_sub<=(op==-6'sd2); alu_start<=1;
                            end
                            tbus_out<=alu_sum; tbus_as<=1; tbus_we<=mem_is_w; tbus_valid<=1; st<=ST_MA;
                        end else if (is_br && (((op==6'sd1)&&((funct==0&&alu_om==2'b01)||(funct!=0&&alu_om!=2'b01))) ||
                                              ((op==6'sd2)&&((funct==-1&&alu_om==2'b00)||(funct!=-1&&alu_om!=2'b00))) ||
                                              ((op==6'sd3)&&(v1_omega!=2'b01)))) begin
                            pc_a_in<=pc; pc_b_in<=(op==6'sd3)?((v1_omega==2'b00)?off5n:off5p):off7; pc_a_uns<=1; pc_start<=1; slot_next_q<=0; st<=ST_BR;
                        end else begin
                            wb_val_q <= (fmt==2'b00 && op==-6'sd13) ? v2 : (fmt==2'b00 && op==-6'sd9) ? imm_w :
                                        (fmt==2'b10 && op==-6'sd5) ? up20 : (is_bit ? bit_res : alu_sum);
                            wb_om_q  <= is_bit ? bit_omega : alu_om;
                            st <= ST_WB;
                        end
                    end
                end
                ST_BR: if (pc_done) begin pc <= pc_sum; slot <= 0; st <= ST_IDLE; end
                ST_WB: begin
                    if (wb_we_q) begin regs[wb_rd_q] <= wb_val_q; omega <= wb_om_q; end
                    if (ra_we_q) regs[6] <= pc_sum;
                    pc <= pc_sum; slot <= slot_next_q; st <= ST_IDLE;
                end
                ST_MA: if (tbus_ready) begin
                    if (fmt==2'b00 && (op==-6'sd2 || op==-6'sd1)) regs[7] <= alu_sum;
                    tbus_out <= m_wdata; tbus_as <= 0; st <= ST_MD;
                end
                ST_MD: if (tbus_ready) begin
                    tbus_valid <= 0;
                    if (|tbus_err) begin fault<=1; halted<=1; running<=0; st<=ST_IDLE; end else begin
                    if (!mem_is_w && lat_rd != 5'd0) begin regs[lat_rd] <= tbus_in; omega <= mem_in_omega; end
                    pc <= pc_sum; slot <= (fmt==2'b10) ? 1'b0 : ~slot; st <= ST_IDLE; end
                end
                default: st <= ST_IDLE;
            endcase
        end
    end

    // Интерфейс AXI4-Lite Slave для управления и чтения регистров ядра со стороны CDU
    always @(posedge ap_clk or negedge ap_rst_n) begin
        if (!ap_rst_n) begin s_axi_dbg_AWREADY<=0; s_axi_dbg_WREADY<=0; s_axi_dbg_BVALID<=0; s_axi_dbg_ARREADY<=0; s_axi_dbg_RVALID<=0; dbg_cmd<=0; dbg_reg_idx<=0; dbg_reg_wdata<=0; dbg_pulse<=0; end
        else begin
            dbg_pulse <= 0;
            s_axi_dbg_AWREADY <= (!s_axi_dbg_AWREADY && s_axi_dbg_AWVALID && s_axi_dbg_WVALID);
            s_axi_dbg_WREADY  <= (!s_axi_dbg_WREADY  && s_axi_dbg_AWVALID && s_axi_dbg_WVALID);
            if (s_axi_dbg_AWREADY && s_axi_dbg_WREADY) begin
                s_axi_dbg_BVALID <= 1;
                case (s_axi_dbg_AWADDR) 7'h00: if (s_axi_dbg_WDATA[0]) dbg_pulse<=1; 7'h10: dbg_cmd<=s_axi_dbg_WDATA[7:0]; 7'h18: dbg_reg_idx<=s_axi_dbg_WDATA[7:0]; 7'h20: dbg_reg_wdata<=s_axi_dbg_WDATA; default:; endcase
            end else if (s_axi_dbg_BVALID && s_axi_dbg_BREADY) s_axi_dbg_BVALID <= 0;
            s_axi_dbg_ARREADY <= (!s_axi_dbg_ARREADY && s_axi_dbg_ARVALID);
            if (s_axi_dbg_ARREADY) begin
                s_axi_dbg_RVALID <= 1;
                case (s_axi_dbg_ARADDR) 7'h28: s_axi_dbg_RDATA<=dbg_rdata_u32; 7'h38: s_axi_dbg_RDATA<=dbg_pc_u32; 7'h48: s_axi_dbg_RDATA<={27'd0,omega,slot,fault,halted}; default: s_axi_dbg_RDATA<=32'd0; endcase
            end else if (s_axi_dbg_RVALID && s_axi_dbg_RREADY) s_axi_dbg_RVALID <= 0;
        end
    end
endmodule
`default_nettype wire
