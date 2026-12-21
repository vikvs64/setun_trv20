`timescale 1ns / 1ps
`default_nettype none

// Универсальный 1-тритный сумматор-вычитатель:
// Кодировка: 00 = (-1 / 0), 01 = (0 / 1), 10 = (+1 / 2)
module trv20_trit_fa (
    input  wire [1:0] a,
    input  wire [1:0] b,
    input  wire [1:0] cin,
    input  wire       a_uns,    // 0: S {-1,0,+1}, 1: U {0,1,2}
    input  wire       b_uns,    // 0: S {-1,0,+1}, 1: U {0,1,2}
    input  wire       res_uns,  // 0: S {-1,0,+1}, 1: U {0,1,2}
    input  wire       sub,      // 0: A + B, 1: A - B (инверсия трита B)
    output reg  [1:0] sum,
    output reg  [1:0] cout
);
    wire [1:0] b_eff = sub ? ((b == 2'b10) ? 2'b00 : ((b == 2'b00) ? 2'b10 : 2'b01)) : b;
    wire signed [3:0] va = (a == 2'b00) ? (a_uns ? 4'sd0 : -4'sd1) : ((a == 2'b10) ? (a_uns ? 4'sd2 : 4'sd1) : (a_uns ? 4'sd1 : 4'sd0));
    wire signed [3:0] vb = (b_eff == 2'b00) ? (b_uns ? 4'sd0 : -4'sd1) : ((b_eff == 2'b10) ? (b_uns ? 4'sd2 : 4'sd1) : (b_uns ? 4'sd1 : 4'sd0));
    wire signed [3:0] vc = (cin == 2'b00) ? -4'sd1 : ((cin == 2'b10) ? 4'sd1 : 4'sd0);
    wire signed [3:0] vs = va + vb + vc;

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

// Комбинаторный срез шириной CHUNK тритов (например, 1 трайт = 5 тритов)
module trv20_trit_chunk #(parameter CHUNK = 5) (
    input  wire [CHUNK*2-1:0] a, b,
    input  wire [1:0]         cin,
    input  wire               a_uns, b_uns, res_uns, sub,
    output wire [CHUNK*2-1:0] sum,
    output wire [1:0]         cout
);
    wire [1:0] c [0:CHUNK];
    assign c[0] = cin;
    assign cout = c[CHUNK];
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
