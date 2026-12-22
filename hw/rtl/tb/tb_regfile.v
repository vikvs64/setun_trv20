/**
 * @file tb_regfile.v
 * @brief Тестбенч регистрового файла trv20_regfile (проверка r0, стека r5 и приоритета CDU).
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Верификационное окружение для модуля trv20_regfile. */
module tb_regfile;
    localparam [39:0] W0 = 40'h55_5555_5555;
    reg clk = 0, rst_n = 0;
    always #5 clk = ~clk;

    reg [4:0] raddr1 = 0, raddr2 = 0, waddr = 0, dbg_raddr = 0, dbg_waddr = 0;
    reg we = 0, slink_push = 0, slink_pop = 0, dbg_we = 0;
    reg [39:0] wdata = W0, slink_wdata = W0, dbg_wdata = W0;
    wire [39:0] rdata1, rdata2, slink_top, dbg_rdata;
    wire [3:0] dbg_slink_sp;

    trv20_regfile dut (
        .clk(clk), .rst_n(rst_n), .raddr1(raddr1), .raddr2(raddr2), .waddr(waddr), .we(we), .wdata(wdata),
        .rdata1(rdata1), .rdata2(rdata2), .slink_push(slink_push), .slink_pop(slink_pop),
        .slink_wdata(slink_wdata), .slink_top(slink_top), .dbg_raddr(dbg_raddr), .dbg_waddr(dbg_waddr),
        .dbg_we(dbg_we), .dbg_wdata(dbg_wdata), .dbg_rdata(dbg_rdata), .dbg_slink_sp(dbg_slink_sp)
    );

    initial begin
        #20 rst_n = 1;
        // 1. Проверка защиты константного нуля r0 и базовой записи/чтения регистров r1, r26
        @(negedge clk); we = 1; waddr = 5'd0;  wdata = 40'hAA_AAAA_AAAA;
        @(negedge clk); we = 1; waddr = 5'd1;  wdata = 40'h66_5555_5559;
        @(negedge clk); we = 1; waddr = 5'd26; wdata = 40'h99_5555_5556;
        @(negedge clk); we = 0; raddr1 = 5'd0; raddr2 = 5'd1; dbg_raddr = 5'd26; #1;
        if (rdata1 !== W0 || rdata2 !== 40'h66_5555_5559 || dbg_rdata !== 40'h99_5555_5556) begin $display("FAIL 1"); $finish; end
        $display("PASS 1: t0 zero-guard + CPU write + CDU read OK");

        // 2. Проверка аппаратного 8-уровневого стека возвратов, отображённого на регистр r5
        @(negedge clk); slink_push = 1; slink_wdata = 40'h55_0000_0001;
        @(negedge clk); slink_push = 1; slink_wdata = 40'h55_0000_0002;
        @(negedge clk); slink_push = 0; #1; raddr1 = 5'd5; #1;
        if (rdata1 !== 40'h55_0000_0002 || dbg_slink_sp !== 4'd2) begin $display("FAIL 2a sp=%0d", dbg_slink_sp); $finish; end
        @(negedge clk); slink_pop = 1;
        @(negedge clk); slink_pop = 0; #1;
        if (rdata1 !== 40'h55_0000_0001 || dbg_slink_sp !== 4'd1) begin $display("FAIL 2b sp=%0d", dbg_slink_sp); $finish; end
        $display("PASS 2: S_LINK (t5) hardware stack push/pop OK");

        // 3. Проверка приоритета отладочной записи CDU при одновременном обращении со стороны CPU
        @(negedge clk); dbg_we = 1; dbg_waddr = 5'd5; dbg_wdata = 40'h55_DEAD_BEEF; we = 1; waddr = 5'd5; wdata = W0;
        @(negedge clk); dbg_we = 0; we = 0; dbg_raddr = 5'd5; #1;
        if (rdata1 !== 40'h55_DEAD_BEEF || dbg_rdata !== 40'h55_DEAD_BEEF) begin $display("FAIL 3"); $finish; end
        $display("PASS 3: CDU priority write to registers & S_LINK OK\nALL REGFILE TESTS PASSED!");
        $finish;
    end
endmodule
`default_nettype wire
