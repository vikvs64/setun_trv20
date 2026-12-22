/**
 * @file trv20_regfile.v
 * @brief Регистровый файл ЭВМ Сетунь TRV20 (27 регистров + аппаратный стек возвратов r5).
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Троичный регистровый файл с двумя портами чтения, портом записи и отладочным портом CDU. */
module trv20_regfile (
    input  wire        clk,          ///< Тактовый сигнал
    input  wire        rst_n,        ///< Асинхронный сброс активным низким уровнем
    input  wire [4:0]  raddr1,       ///< Адрес первого читаемого регистра (0..26)
    input  wire [4:0]  raddr2,       ///< Адрес второго читаемого регистра (0..26)
    input  wire [4:0]  waddr,        ///< Адрес записываемого регистра (1..26)
    input  wire        we,           ///< Разрешение записи в регистр
    input  wire [39:0] wdata,        ///< Данные для записи (20 тритов)
    output wire [39:0] rdata1,       ///< Данные первого порта чтения
    output wire [39:0] rdata2,       ///< Данные второго порта чтения
    input  wire        slink_push,   ///< Строб сохранения адреса возврата в стек (вызов подпрограммы)
    input  wire        slink_pop,    ///< Строб извлечения адреса возврата из стека (возврат)
    input  wire [39:0] slink_wdata,  ///< Адрес возврата для помещения в стек
    output wire [39:0] slink_top,    ///< Текущая вершина стека возвратов (отображается на регистр r5)
    input  wire [4:0]  dbg_raddr,    ///< Отладочный адрес чтения от блока CDU
    input  wire [4:0]  dbg_waddr,    ///< Отладочный адрес записи от блока CDU
    input  wire        dbg_we,       ///< Разрешение отладочной записи (имеет приоритет над CPU)
    input  wire [39:0] dbg_wdata,    ///< Отладочные данные для записи
    output wire [39:0] dbg_rdata,    ///< Отладочные данные чтения
    output wire [3:0]  dbg_slink_sp  ///< Текущий указатель глубины стека возвратов (0..8)
);
    localparam [39:0] W0 = 40'h55_5555_5555; // Троичный ноль (регистр r0 и пустой стек)

    // Распределённая память (LUTRAM) для 27 регистров и 8-уровневого стека возвратов r5
    (* ram_style = "distributed" *) reg [39:0] regs [0:31];
    (* ram_style = "distributed" *) reg [39:0] slink_stk [0:7];
    reg [3:0] slink_sp;

    integer k;
    initial begin
        for (k = 0; k < 32; k = k + 1) regs[k] = W0;
        for (k = 0; k < 8; k = k + 1)  slink_stk[k] = W0;
    end

    // Арбитраж записи: отладочный блок CDU имеет приоритет над конвейером процессора
    wire        eff_we    = dbg_we || we;
    wire [4:0]  eff_waddr = dbg_we ? dbg_waddr : waddr;
    wire [39:0] eff_wdata = dbg_we ? dbg_wdata : wdata;

    assign slink_top    = (slink_sp == 4'd0) ? W0 : slink_stk[slink_sp[2:0] - 3'd1];
    assign dbg_slink_sp = slink_sp;

    // Асинхронное чтение: r0 всегда 0, r5 возвращает вершину стека slink_top
    assign rdata1    = (raddr1 == 5'd0 || raddr1 > 5'd26)       ? W0 : ((raddr1 == 5'd5)    ? slink_top : regs[raddr1]);
    assign rdata2    = (raddr2 == 5'd0 || raddr2 > 5'd26)       ? W0 : ((raddr2 == 5'd5)    ? slink_top : regs[raddr2]);
    assign dbg_rdata = (dbg_raddr == 5'd0 || dbg_raddr > 5'd26) ? W0 : ((dbg_raddr == 5'd5) ? slink_top : regs[dbg_raddr]);

    // Синхронная запись в массив РОН и обновление вершины стека r5
    always @(posedge clk) begin
        if (eff_we && eff_waddr >= 5'd1 && eff_waddr <= 5'd26) regs[eff_waddr] <= eff_wdata;
        if (eff_we && eff_waddr == 5'd5) slink_stk[(slink_sp == 4'd0) ? 3'd0 : (slink_sp[2:0] - 3'd1)] <= eff_wdata;
        else if (slink_push && slink_sp < 4'd8) slink_stk[slink_sp[2:0]] <= slink_wdata;
    end

    // Управление указателем стека возвратов (адрес 31 в dbg_waddr сбрасывает указатель)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) slink_sp <= 4'd0;
        else if (dbg_we && dbg_waddr == 5'd31) slink_sp <= 4'd0;
        else if (eff_we && eff_waddr == 5'd5 && slink_sp == 4'd0) slink_sp <= 4'd1;
        else if (slink_push && slink_sp < 4'd8) slink_sp <= slink_sp + 4'd1;
        else if (slink_pop && slink_sp > 4'd0)  slink_sp <= slink_sp - 4'd1;
    end
endmodule
`default_nettype wire
