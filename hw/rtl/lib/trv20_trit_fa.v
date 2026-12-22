/**
 * @file trv20_trit_fa.v
 * @brief Базовый однотритный полный сумматор-вычитатель и параметризуемый комбинаторный срез.
 *
 * Кодировка 2-битного представления трита:
 * - 2'b00: -1 (в знаковом режиме S) или 0 (в беззнаковом U);
 * - 2'b01:  0 (в знаковом режиме S) или 1 (в беззнаковом U);
 * - 2'b10: +1 (в знаковом режиме S) или 2 (в беззнаковом U).
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Однотритный универсальный сумматор-вычитатель для знаковой и беззнаковой арифметики. */
module trv20_trit_fa (
    input  wire [1:0] a,       ///< Первый входной трит
    input  wire [1:0] b,       ///< Второй входной трит
    input  wire [1:0] cin,     ///< Входной трит переноса/заёма
    input  wire       a_uns,   ///< Формат операнда A: 0 — симметричный {-1,0,+1}, 1 — беззнаковый {0,1,2}
    input  wire       b_uns,   ///< Формат операнда B: 0 — симметричный {-1,0,+1}, 1 — беззнаковый {0,1,2}
    input  wire       res_uns, ///< Формат результата: 0 — симметричный {-1,0,+1}, 1 — беззнаковый {0,1,2}
    input  wire       sub,     ///< Режим операции: 0 — сложение (A + B), 1 — вычитание (A - B)
    output reg  [1:0] sum,     ///< Результирующий трит суммы/разности
    output reg  [1:0] cout     ///< Выходной трит переноса/заёма
);
    // При вычитании инвертируем трит B (-1 <-> +1 в знаковом, 0 <-> 2 в беззнаковом режиме)
    wire [1:0] b_eff = sub ? ((b == 2'b10) ? 2'b00 : ((b == 2'b00) ? 2'b10 : 2'b01)) : b;

    // Преобразование 2-битных кодов в целочисленные значения для арифметического расчёта
    wire signed [3:0] va = (a == 2'b00) ? (a_uns ? 4'sd0 : -4'sd1) : ((a == 2'b10) ? (a_uns ? 4'sd2 : 4'sd1) : (a_uns ? 4'sd1 : 4'sd0));
    wire signed [3:0] vb = (b_eff == 2'b00) ? (b_uns ? 4'sd0 : -4'sd1) : ((b_eff == 2'b10) ? (b_uns ? 4'sd2 : 4'sd1) : (b_uns ? 4'sd1 : 4'sd0));
    wire signed [3:0] vc = (cin == 2'b00) ? -4'sd1 : ((cin == 2'b10) ? 4'sd1 : 4'sd0);
    wire signed [3:0] vs = va + vb + vc;

    // Нормализация суммы в диапазон выбранного формата и формирование переноса
    always @(*) begin
        if (res_uns) begin
            if (vs > 4'sd2)       begin cout = 2'b10; sum = (vs == 4'sd3) ? 2'b00 : ((vs == 4'sd4) ? 2'b01 : 2'b10); end
            else if (vs < 4'sd0)  begin cout = 2'b00; sum = (vs == -4'sd1) ? 2'b10 : ((vs == -4'sd2) ? 2'b01 : 2'b00); end
            else                  begin cout = 2'b01; sum = (vs == 4'sd0) ? 2'b00 : ((vs == 4'sd1) ? 2'b01 : 2'b10); end
        end else begin
            if (vs > 4'sd1)       begin cout = 2'b10; sum = (vs == 4'sd2) ? 2'b00 : ((vs == 4'sd3) ? 2'b01 : 2'b10); end
            else if (vs < -4'sd1) begin cout = 2'b00; sum = (vs == -4'sd2) ? 2'b10 : ((vs == -4'sd3) ? 2'b01 : 2'b00); end
            else                  begin cout = 2'b01; sum = (vs == -4'sd1) ? 2'b00 : ((vs == 4'sd0) ? 2'b01 : 2'b10); end
        end
    end
endmodule

/** @brief Комбинаторный многотритный срез сумматора (цепочка последовательного переноса шириной CHUNK тритов). */
module trv20_trit_chunk #(
    parameter CHUNK = 5 ///< Разрядность комбинаторного среза в тритах (по умолчанию 1 трайт = 5 тритов)
) (
    input  wire [CHUNK*2-1:0] a,       ///< Вектор тритов операнда A
    input  wire [CHUNK*2-1:0] b,       ///< Вектор тритов операнда B
    input  wire [1:0]         cin,     ///< Входной перенос в младший трит среза
    input  wire               a_uns,   ///< Признак беззнакового формата операнда A
    input  wire               b_uns,   ///< Признак беззнакового формата операнда B
    input  wire               res_uns, ///< Признак беззнакового формата результата
    input  wire               sub,     ///< Режим вычитания (1) или сложения (0)
    output wire [CHUNK*2-1:0] sum,     ///< Вектор тритов суммы/разности среза
    output wire [1:0]         cout     ///< Выходной перенос из старшего трита среза
);
    wire [1:0] c [0:CHUNK];
    assign c[0] = cin;
    assign cout = c[CHUNK];

    // Каскадное соединение однотритных сумматоров от младшего разряда к старшему
    genvar k;
    generate
        for (k = 0; k < CHUNK; k = k + 1) begin : gen_fa
            trv20_trit_fa u_fa (
                .a(a[k*2 +: 2]), .b(b[k*2 +: 2]), .cin(c[k]),
                .a_uns(a_uns), .b_uns(b_uns), .res_uns(res_uns), .sub(sub),
                .sum(sum[k*2 +: 2]), .cout(c[k+1])
            );
        end
    endgenerate
endmodule
`default_nettype wire
