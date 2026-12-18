`timescale 1ns / 1ps
`default_nettype none

module trv20_adder20 (
    input  wire [39:0] a, input wire [39:0] b, input wire sub,
    output reg  [39:0] sum
);
    integer i; reg [1:0] ta, tb, c; reg signed [2:0] va, vb, vc, vs;
    always @(*) begin
        c = 2'b01;
        for (i = 0; i < 20; i = i + 1) begin
            ta = a[i*2 +: 2]; tb = b[i*2 +: 2];
            if (sub) tb = (tb == 2'b10) ? 2'b00 : ((tb == 2'b00) ? 2'b10 : 2'b01);
            va = (ta == 2'b10) ? 3'sd1 : ((ta == 2'b00) ? -3'sd1 : 3'sd0);
            vb = (tb == 2'b10) ? 3'sd1 : ((tb == 2'b00) ? -3'sd1 : 3'sd0);
            vc = (c  == 2'b10) ? 3'sd1 : ((c  == 2'b00) ? -3'sd1 : 3'sd0);
            vs = va + vb + vc;
            if (vs > 3'sd1) begin c = 2'b10; vs = vs - 3'sd3; end
            else if (vs < -3'sd1) begin c = 2'b00; vs = vs + 3'sd3; end
            else c = 2'b01;
            sum[i*2 +: 2] = (vs == 3'sd1) ? 2'b10 : ((vs == -3'sd1) ? 2'b00 : 2'b01);
        end
    end
endmodule

module trv20_bitwise_alu (
    input  wire [39:0] a, input wire [39:0] b, input wire [2:0] op, input wire [4:0] shamt,
    output reg  [39:0] res, output reg [1:0] omega
);
    integer i; reg [1:0] ta, tb, tr;
    always @(*) begin
        res = 40'h55_5555_5555;
        if (op == 3'd4) res = (shamt >= 5'd20) ? 40'h55_5555_5555 : ((a << (shamt * 2)) | (40'h55_5555_5555 >> ((20 - shamt) * 2)));
        else if (op == 3'd5) res = (shamt >= 5'd20) ? 40'h55_5555_5555 : ((a >> (shamt * 2)) | (40'h55_5555_5555 << ((20 - shamt) * 2)));
        else for (i = 0; i < 20; i = i + 1) begin
            ta = a[i*2 +: 2]; tb = b[i*2 +: 2];
            case (op)
                3'd0: tr = (ta == 2'b01 || tb == 2'b01) ? 2'b01 : ((ta == tb) ? 2'b10 : 2'b00);
                3'd1: tr = (ta == 2'b00 || tb == 2'b00) ? 2'b00 : ((ta == 2'b01 || tb == 2'b01) ? 2'b01 : 2'b10);
                3'd2: tr = (ta == 2'b10 || tb == 2'b10) ? 2'b10 : ((ta == 2'b01 || tb == 2'b01) ? 2'b01 : 2'b00);
                3'd3: tr = (ta == 2'b10) ? 2'b00 : ((ta == 2'b00) ? 2'b10 : 2'b01);
                default: tr = ta;
            endcase
            res[i*2 +: 2] = tr;
        end
        omega = 2'b01;
        for (i = 0; i < 18; i = i + 1) if (res[i*2 +: 2] != 2'b01) omega = res[i*2 +: 2];
    end
endmodule

module trv20_tryte_pack (input wire [39:0] w20, output wire [31:0] u32);
    reg [8:0] enc_lut [0:1023];
    initial $readmemh("tbus_enc_lut.mem", enc_lut);
    assign u32 = {enc_lut[w20[39:30]][7:0], enc_lut[w20[29:20]][7:0], enc_lut[w20[19:10]][7:0], enc_lut[w20[9:0]][7:0]};
endmodule

module trv20_tryte_unpack (input wire [31:0] u32, output wire [39:0] w20);
    reg [9:0] dec_lut [0:255];
    initial $readmemh("tbus_dec_lut.mem", dec_lut);
    assign w20 = {dec_lut[u32[31:24]], dec_lut[u32[23:16]], dec_lut[u32[15:8]], dec_lut[u32[7:0]]};
endmodule
`default_nettype wire
