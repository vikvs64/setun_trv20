`timescale 1ns / 1ps
`default_nettype none

module trv20_word20_to_s32 (
    input  wire [39:0] w20,
    output reg  signed [31:0] val
);
    integer i;
    reg signed [31:0] p3;
    always @(*) begin
        val = 32'sd0;
        p3  = 32'sd1;
        for (i = 0; i < 20; i = i + 1) begin
            case (w20[i*2 +: 2])
                2'b00: val = val - p3;
                2'b10: val = val + p3;
                default: ;
            endcase
            p3 = (p3 <<< 1) + p3;
        end
    end
endmodule

module trv20_s32_to_word20 (
    input  wire signed [31:0] val,
    output reg  [39:0] w20
);
    integer i;
    reg neg;
    reg [31:0] av, q, r;
    always @(*) begin
        w20 = 40'h55_5555_5555;
        neg = (val < 32'sd0);
        av  = neg ? (-val) : val;
        for (i = 0; i < 20; i = i + 1) begin
            q = av / 32'd3;
            r = av - ((q << 1) + q);
            if (r == 32'd2) begin
                w20[i*2 +: 2] = neg ? 2'b10 : 2'b00;
                av = q + 32'd1;
            end else if (r == 32'd1) begin
                w20[i*2 +: 2] = neg ? 2'b00 : 2'b10;
                av = q;
            end else begin
                w20[i*2 +: 2] = 2'b01;
                av = q;
            end
        end
    end
endmodule

module trv20_bitwise_alu (
    input  wire [39:0] a,
    input  wire [39:0] b,
    input  wire [2:0]  op,   // 0:MUL3, 1:MIN, 2:MAX, 3:INV, 4:SHL, 5:SHR
    input  wire [4:0]  shamt,
    output reg  [39:0] res,
    output reg  [1:0]  omega
);
    integer i;
    reg [1:0] ta, tb, tr;
    always @(*) begin
        res = 40'h55_5555_5555;
        if (op == 3'd4) begin
            res = (shamt >= 5'd20) ? 40'h55_5555_5555 : ((a << (shamt * 2)) | (40'h55_5555_5555 >> ((20 - shamt) * 2)));
        end else if (op == 3'd5) begin
            res = (shamt >= 5'd20) ? 40'h55_5555_5555 : ((a >> (shamt * 2)) | (40'h55_5555_5555 << ((20 - shamt) * 2)));
        end else begin
            for (i = 0; i < 20; i = i + 1) begin
                ta = a[i*2 +: 2]; tb = b[i*2 +: 2];
                case (op)
                    3'd0: tr = (ta == 2'b01 || tb == 2'b01) ? 2'b01 : ((ta == tb) ? 2'b10 : 2'b00); // MUL3
                    3'd1: tr = (ta == 2'b00 || tb == 2'b00) ? 2'b00 : ((ta == 2'b01 || tb == 2'b01) ? 2'b01 : 2'b10); // MIN
                    3'd2: tr = (ta == 2'b10 || tb == 2'b10) ? 2'b10 : ((ta == 2'b01 || tb == 2'b01) ? 2'b01 : 2'b00); // MAX
                    3'd3: tr = (ta == 2'b10) ? 2'b00 : ((ta == 2'b00) ? 2'b10 : 2'b01); // INV
                    default: tr = ta;
                endcase
                res[i*2 +: 2] = tr;
            end
        end
        omega = 2'b01;
        for (i = 0; i < 18; i = i + 1)
            if (res[i*2 +: 2] != 2'b01) omega = res[i*2 +: 2];
    end
endmodule

module trv20_tryte_pack (
    input  wire [39:0] w20,
    output reg  [31:0] u32
);
    integer b, t;
    reg [7:0] acc, w3;
    always @(*) begin
        for (b = 0; b < 4; b = b + 1) begin
            acc = 8'd0; w3 = 8'd1;
            for (t = 0; t < 5; t = t + 1) begin
                case (w20[(b*10 + t*2) +: 2])
                    2'b01: acc = acc + w3;
                    2'b10: acc = acc + (w3 << 1);
                    default: ;
                endcase
                w3 = (w3 << 1) + w3;
            end
            u32[b*8 +: 8] = acc;
        end
    end
endmodule
module trv20_tryte_unpack (
    input  wire [31:0] u32,
    output reg  [39:0] w20
);
    integer b, t;
    reg [7:0] v, q, r;
    always @(u32) begin
        w20 = 40'h55_5555_5555;
        for (b = 0; b < 4; b = b + 1) begin
            v = (u32[b*8 +: 8] > 8'd242) ? 8'd121 : u32[b*8 +: 8];
            for (t = 0; t < 5; t = t + 1) begin
                q = v / 8'd3;
                r = v - ((q << 1) + q);
                w20[(b*10 + t*2) +: 2] = (r == 8'd2) ? 2'b10 : ((r == 8'd1) ? 2'b01 : 2'b00);
                v = q;
            end
        end
    end
endmodule
module trv20_uword20_to_u32 (input wire [39:0] w20, output reg [31:0] val);
    integer i; reg [31:0] p3;
    always @(*) begin
        val = 32'd0; p3 = 32'd1;
        for (i = 0; i < 20; i = i + 1) begin
            if (w20[i*2 +: 2] == 2'b01) val = val + p3;
            else if (w20[i*2 +: 2] == 2'b10) val = val + (p3 << 1);
            p3 = (p3 << 1) + p3;
        end
    end
endmodule

module trv20_u32_to_uword20 (input wire [31:0] val, output reg [39:0] w20);
    integer i; reg [31:0] av, q, r;
    always @(*) begin
        w20 = 40'd0; av = val;
        for (i = 0; i < 20; i = i + 1) begin
            q = av / 32'd3; r = av - ((q << 1) + q);
            w20[i*2 +: 2] = r[1:0]; av = q;
        end
    end
endmodule
`default_nettype wire


