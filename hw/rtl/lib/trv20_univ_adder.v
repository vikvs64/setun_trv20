/**
 * @file trv20_univ_adder.v
 * @brief Универсальный параметризуемый 20-тритный сумматор-вычитатель ЭВМ Сетунь TRV20.
 *
 * Поддерживает два варианта синтеза в зависимости от параметра CHUNK:
 * - Параллельный (CHUNK == WIDTH): вычисление за 1 такт;
 * - Последовательный (CHUNK < WIDTH): пошаговая обработка срезами по CHUNK тритов (например, по 1 трайту).
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Универсальный N-тритный сумматор с формированием переноса и флага знака omega. */
module trv20_univ_adder #(
    parameter WIDTH = 20, ///< Полная разрядность операндов в тритах (по умолчанию 20 тритов)
    parameter CHUNK = 5   ///< Ширина обрабатываемого среза за один такт (по умолчанию 5 тритов = 1 трайт)
) (
    input  wire               clk,     ///< Тактовый сигнал
    input  wire               rst_n,   ///< Асинхронный сброс активным низким уровнем
    input  wire               start,   ///< Строб запуска вычисления
    input  wire [WIDTH*2-1:0] a,       ///< Первый операнд (WIDTH тритов)
    input  wire [WIDTH*2-1:0] b,       ///< Второй операнд (WIDTH тритов)
    input  wire               a_uns,   ///< Формат операнда A: 0 — знаковый, 1 — беззнаковый
    input  wire               b_uns,   ///< Формат операнда B: 0 — знаковый, 1 — беззнаковый
    input  wire               res_uns, ///< Формат результата: 0 — знаковый, 1 — беззнаковый
    input  wire               sub,     ///< Режим операции: 0 — сложение (A + B), 1 — вычитание (A - B)
    output reg  [WIDTH*2-1:0] sum,     ///< Зафиксированный результат операции
    output reg  [1:0]         cout,    ///< Выходной трит переноса/заёма из старшего трита
    output reg  [1:0]         omega,   ///< Признак знака результата (знак старшего ненулевого трита)
    output reg                busy,    ///< Флаг занятости многотактового вычисления
    output reg                done     ///< Однотактный импульс готовности результата
);
    integer i;
    reg [1:0] om_next;

    generate
    if (CHUNK == WIDTH) begin : gen_par
        // Однотактный параллельный тракт вычисления полной ширины WIDTH
        wire [WIDTH*2-1:0] w_sum;
        wire [1:0]         w_cout;

        // При беззнаковом вычитании (A - B) подаём начальный перенос +1 для дополнения до 3
        trv20_trit_chunk #(.CHUNK(WIDTH)) u_chunk (
            .a(a), .b(b), .cin((sub && b_uns) ? 2'b10 : 2'b01),
            .a_uns(a_uns), .b_uns(b_uns), .res_uns(res_uns), .sub(sub),
            .sum(w_sum), .cout(w_cout)
        );

        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) begin
                busy <= 0; done <= 0; sum <= 0; cout <= 2'b01; omega <= 2'b01;
            end else begin
                busy <= 0;
                done <= start;
                if (start) begin
                    sum <= w_sum;
                    cout <= w_cout;
                    // Вычисление признака omega: поиск старшего ненулевого трита результата
                    om_next = 2'b01;
                    for (i = 0; i < WIDTH; i = i + 1)
                        if (w_sum[i*2 +: 2] != (res_uns ? 2'b00 : 2'b01)) om_next = w_sum[i*2 +: 2];
                    omega <= om_next;
                end
            end
        end
    end else begin : gen_seq
        // Последовательный сдвиговый тракт по срезам шириной CHUNK тритов
        localparam STEPS = WIDTH / CHUNK;
        reg [WIDTH*2-1:0] sr_a, sr_b, sr_sum;
        reg [1:0]         c_reg;
        reg [4:0]         step_cnt;
        wire [CHUNK*2-1:0] chunk_sum;
        wire [1:0]         chunk_cout;
        wire [WIDTH*2-1:0] next_sum = {chunk_sum, sr_sum[WIDTH*2-1 : CHUNK*2]};

        trv20_trit_chunk #(.CHUNK(CHUNK)) u_chunk (
            .a(sr_a[CHUNK*2-1:0]), .b(sr_b[CHUNK*2-1:0]), .cin(c_reg),
            .a_uns(a_uns), .b_uns(b_uns), .res_uns(res_uns), .sub(sub),
            .sum(chunk_sum), .cout(chunk_cout)
        );

        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) begin
                busy <= 0; done <= 0; step_cnt <= 0; c_reg <= 2'b01;
                sr_a <= 0; sr_b <= 0; sr_sum <= 0; sum <= 0; cout <= 2'b01; omega <= 2'b01;
            end else begin
                done <= 0;
                if (start && !busy) begin
                    sr_a <= a; sr_b <= b;
                    c_reg <= (sub && b_uns) ? 2'b10 : 2'b01;
                    step_cnt <= 0; busy <= 1;
                end else if (busy) begin
                    // Сдвиг операндов и накопление результата на CHUNK тритов вправо
                    sr_a <= {{(CHUNK*2){1'b0}}, sr_a[WIDTH*2-1 : CHUNK*2]};
                    sr_b <= {{(CHUNK*2){1'b0}}, sr_b[WIDTH*2-1 : CHUNK*2]};
                    sr_sum <= next_sum;
                    c_reg <= chunk_cout;
                    if (step_cnt == STEPS - 1) begin
                        busy <= 0; done <= 1; sum <= next_sum; cout <= chunk_cout;
                        om_next = 2'b01;
                        for (i = 0; i < WIDTH; i = i + 1)
                            if (next_sum[i*2 +: 2] != (res_uns ? 2'b00 : 2'b01)) om_next = next_sum[i*2 +: 2];
                        omega <= om_next;
                    end else begin
                        step_cnt <= step_cnt + 5'd1;
                    end
                end
            end
        end
    end
    endgenerate
endmodule
`default_nettype wire
