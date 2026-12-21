`timescale 1ns / 1ps
`default_nettype none

module trv20_logic_shifter #(parameter REGISTERED = 1) (
    input  wire        clk, rst_n, setun_18,
    input  wire [39:0] a, b,
    input  wire [2:0]  op,      // 0:MIN, 1:MAX, 2:MUL3, 3:INV, 4:SHL, 5:SHR, 6:NORM
    input  wire [4:0]  shamt,
    output reg  [39:0] res,
    output reg  [1:0]  omega,
    output reg  [4:0]  norm_shifts
);
    localparam [39:0] W20_ZERO = 40'h55_5555_5555;
    integer i; reg [1:0] ta, tb, tr, om_c; reg [39:0] res_c; reg [4:0] msb_18, sh_eff;

    always @(*) begin
        msb_18 = 5'd17;
        for (i = 0; i < 18; i = i + 1) if (a[i*2 +: 2] != 2'b01) msb_18 = i[4:0];
        norm_shifts = (op == 3'd6) ? (5'd17 - msb_18) : 5'd0;
        sh_eff = (op == 3'd6) ? norm_shifts : shamt;
        res_c = W20_ZERO;

        if (op == 3'd4 || op == 3'd6) begin
            res_c = (sh_eff >= 5'd20) ? W20_ZERO : ((a << (sh_eff * 2)) | (W20_ZERO >> ((20 - sh_eff) * 2)));
            if (op == 3'd6) res_c[39:36] = a[39:36];
        end else if (op == 3'd5)
            res_c = (shamt >= 5'd20) ? W20_ZERO : ((a >> (shamt * 2)) | (W20_ZERO << ((20 - shamt) * 2)));
        else for (i = 0; i < 20; i = i + 1) begin
            ta = a[i*2 +: 2]; tb = b[i*2 +: 2];
            case (op)
                3'd0: tr = (ta == 2'b00 || tb == 2'b00) ? 2'b00 : ((ta == 2'b01 || tb == 2'b01) ? 2'b01 : 2'b10); // MIN
                3'd1: tr = (ta == 2'b10 || tb == 2'b10) ? 2'b10 : ((ta == 2'b01 || tb == 2'b01) ? 2'b01 : 2'b00); // MAX
                3'd2: tr = (ta == 2'b01 || tb == 2'b01) ? 2'b01 : ((ta == tb) ? 2'b10 : 2'b00);                   // MUL3
                3'd3: tr = (ta == 2'b10) ? 2'b00 : ((ta == 2'b00) ? 2'b10 : 2'b01);                               // INV
                default: tr = ta;
            endcase
            res_c[i*2 +: 2] = tr;
        end
        om_c = 2'b01;
        for (i = 0; i < 20; i = i + 1)
            if ((!setun_18 || i < 18) && res_c[i*2 +: 2] != 2'b01) om_c = res_c[i*2 +: 2];
    end

    generate if (REGISTERED) begin : gen_reg
        always @(posedge clk or negedge rst_n)
            if (!rst_n) begin res <= W20_ZERO; omega <= 2'b01; end else begin res <= res_c; omega <= om_c; end
    end else begin : gen_comb
        always @(*) begin res = res_c; omega = om_c; end
    end endgenerate
endmodule
`default_nettype wire
