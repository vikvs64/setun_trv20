/**
 * @file tb_univ_adder.v
 * @brief Тестбенч универсального сумматора trv20_univ_adder во всех 8 смешанных режимах S/U.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Верификационное окружение для сравнения конфигураций CHUNK=5 и CHUNK=1. */
module tb_univ_adder;
    reg clk = 0, rst_n = 0, start = 0;
    always #5 clk = ~clk;

    reg [39:0] a, b;
    reg a_uns, b_uns, res_uns, sub;
    wire [39:0] sum_5, sum_1;
    wire [1:0]  cout_5, cout_1, om_5, om_1;
    wire        busy_5, done_5, busy_1, done_1;

    trv20_univ_adder #(.WIDTH(20), .CHUNK(5)) u_chunk5 (
        .clk(clk), .rst_n(rst_n), .start(start), .a(a), .b(b),
        .a_uns(a_uns), .b_uns(b_uns), .res_uns(res_uns), .sub(sub),
        .sum(sum_5), .cout(cout_5), .omega(om_5), .busy(busy_5), .done(done_5)
    );

    trv20_univ_adder #(.WIDTH(20), .CHUNK(1)) u_chunk1 (
        .clk(clk), .rst_n(rst_n), .start(start), .a(a), .b(b),
        .a_uns(a_uns), .b_uns(b_uns), .res_uns(res_uns), .sub(sub),
        .sum(sum_1), .cout(cout_1), .omega(om_1), .busy(busy_1), .done(done_1)
    );

    // Эталонная упаковка целого 64-битного числа в 20-тритный вектор (симметричный или беззнаковый)
    function [39:0] pack_t20(input signed [63:0] val, input uns);
        integer i; reg signed [63:0] v, r;
        begin
            v = val;
            for (i = 0; i < 20; i = i + 1) begin
                if (uns) begin
                    r = v % 3; if (r < 0) r = r + 3; v = (v - r) / 3;
                    pack_t20[i*2 +: 2] = (r == 0) ? 2'b00 : ((r == 1) ? 2'b01 : 2'b10);
                end else begin
                    r = v % 3; if (r < 0) r = r + 3;
                    if (r == 2) r = -1; v = (v - r) / 3;
                    pack_t20[i*2 +: 2] = (r == -1) ? 2'b00 : ((r == 0) ? 2'b01 : 2'b10);
                end
            end
        end
    endfunction

    // Задача запуска одного тестового набора и сверки обоих сумматоров с эталоном
    task run_case(input [63:0] name, input signed [63:0] va, vb, input au, bu, ru, is_sub);
        integer c5, c1; reg signed [63:0] exp_val; reg [39:0] exp_t20;
        begin
            a = pack_t20(va, au); b = pack_t20(vb, bu);
            a_uns = au; b_uns = bu; res_uns = ru; sub = is_sub;
            exp_val = is_sub ? (va - vb) : (va + vb);
            exp_t20 = pack_t20(exp_val, ru);
            @(negedge clk); start = 1; @(negedge clk); start = 0;
            c5 = 1; c1 = 1;
            while (!done_5) begin @(negedge clk); c5 = c5 + 1; end
            while (!done_1) begin @(negedge clk); c1 = c1 + 1; end
            if (sum_5 !== exp_t20 || sum_1 !== exp_t20 || cout_5 !== cout_1 || om_5 !== om_1) begin
                $display("FAIL [%s]: va=%0d vb=%0d exp=%h s5=%h s1=%h", name, va, vb, exp_t20, sum_5, sum_1);
                $finish;
            end
            $display("PASS [%s]: %0d %s %0d = %0d | cycles: CHUNK5=%0d, CHUNK1=%0d | omega=%b",
                     name, va, is_sub ? "-" : "+", vb, exp_val, c5, c1, om_5);
        end
    endtask

    initial begin
        #20 rst_n = 1;
        // Проверка всех 8 комбинаций знаковых (S) и беззнаковых (U) форматов операндов/результата
        run_case("S+S->S", -12345,  67890, 0, 0, 0, 0);
        run_case("S-S->S",  12345, -67890, 0, 0, 0, 1);
        run_case("U+S->U",  10000,   -250, 1, 0, 1, 0);
        run_case("U-S->U",  10000,   -250, 1, 0, 1, 1);
        run_case("U+U->U", 500000, 123456, 1, 1, 1, 0);
        run_case("U-U->U", 500000, 123456, 1, 1, 1, 1);
        run_case("S+U->U",   -100,  50000, 0, 1, 1, 0);
        run_case("S-U->S",  12345,  50000, 0, 1, 0, 1);
        $display("ALL 8 MODES VERIFIED SUCCESSFULLY!");
        $finish;
    end
endmodule
`default_nettype wire
