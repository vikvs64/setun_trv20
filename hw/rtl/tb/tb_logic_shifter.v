/**
 * @file tb_logic_shifter.v
 * @brief Тестбенч для проверки блока троичной логики Клини, сдвигов и нормализации мантиссы.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Верификационное окружение для модуля trv20_logic_shifter. */
module tb_logic_shifter;
    localparam [39:0] W0 = 40'h55_5555_5555;
    reg clk = 0, rst_n = 0, setun_18 = 0;
    always #5 clk = ~clk;

    reg [39:0] a, b;
    reg [2:0]  op;
    reg [4:0]  shamt;
    wire [39:0] res;
    wire [1:0]  omega;
    wire [4:0]  norm_shifts;

    trv20_logic_shifter #(.REGISTERED(1)) dut (
        .clk(clk), .rst_n(rst_n), .setun_18(setun_18),
        .a(a), .b(b), .op(op), .shamt(shamt),
        .res(res), .omega(omega), .norm_shifts(norm_shifts)
    );

    // Задача сверки результата, признака знака omega и счётчика сдвигов нормализации
    task chk(input [63:0] tag, input [39:0] exp_r, input [1:0] exp_om, input [4:0] exp_sh);
        begin
            @(negedge clk); @(negedge clk);
            if (res !== exp_r || omega !== exp_om || norm_shifts !== exp_sh) begin
                $display("FAIL [%s]: res=%h (exp %h) om=%b (exp %b) sh=%0d (exp %0d)",
                         tag, res, exp_r, omega, exp_om, norm_shifts, exp_sh);
                $finish;
            end
            $display("PASS [%s]: res=%h | omega=%b | shifts=%0d", tag, res, omega, norm_shifts);
        end
    endtask

    initial begin
        #20 rst_n = 1;
        // Проверка потритной логики Клини (MIN, MAX, MUL3, INV) и сдвигов (SHL, SHR)
        a = {34'h15_5555_555, 6'b10_01_00}; // младшие 3 трита: +, 0, -
        b = {34'h15_5555_555, 6'b00_10_10}; // младшие 3 трита: -, +, +
        shamt = 5'd2;
        op = 3'd0; chk("MIN",  {34'h15_5555_555, 6'b00_01_00}, 2'b00, 5'd0);
        op = 3'd1; chk("MAX",  {34'h15_5555_555, 6'b10_10_10}, 2'b10, 5'd0);
        op = 3'd2; chk("MUL3", {34'h15_5555_555, 6'b00_01_00}, 2'b00, 5'd0);
        op = 3'd3; chk("INV",  {34'h15_5555_555, 6'b00_01_10}, 2'b00, 5'd0);
        op = 3'd4; chk("SHL2", {30'h15_5555_55, 6'b10_01_00, 4'b0101}, 2'b10, 5'd0);
        op = 3'd5; chk("SHR2", {38'h15_5555_5555, 2'b10}, 2'b10, 5'd0);

        // Проверка нормализации 18-тритной мантиссы (NORM) с сохранением старших 2 тритов порядка
        setun_18 = 1; a = {4'b10_01, 32'h5555_5555, 4'b00_01}; // трит[19]=+, трит[1]=-
        op = 3'd6; chk("NORM", {4'b10_01, 2'b00, 34'h1555_55555}, 2'b00, 5'd16);
        $display("ALL LOGIC & SHIFTER TESTS PASSED!");
        $finish;
    end
endmodule
`default_nettype wire
