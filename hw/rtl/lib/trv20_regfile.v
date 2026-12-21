`timescale 1ns / 1ps
`default_nettype none

module trv20_regfile (
    input  wire        clk, rst_n,
    input  wire [4:0]  raddr1, raddr2, waddr,
    input  wire        we,
    input  wire [39:0] wdata,
    output wire [39:0] rdata1, rdata2,
    input  wire        slink_push, slink_pop,
    input  wire [39:0] slink_wdata,
    output wire [39:0] slink_top,
    input  wire [4:0]  dbg_raddr, dbg_waddr,
    input  wire        dbg_we,
    input  wire [39:0] dbg_wdata,
    output wire [39:0] dbg_rdata,
    output wire [3:0]  dbg_slink_sp
);
    localparam [39:0] W0 = 40'h55_5555_5555;
    (* ram_style = "distributed" *) reg [39:0] regs [0:31];
    (* ram_style = "distributed" *) reg [39:0] slink_stk [0:7];
    reg [3:0] slink_sp;

    integer k;
    initial begin
        for (k = 0; k < 32; k = k + 1) regs[k] = W0;
        for (k = 0; k < 8; k = k + 1)  slink_stk[k] = W0;
    end

    wire        eff_we    = dbg_we || we;
    wire [4:0]  eff_waddr = dbg_we ? dbg_waddr : waddr;
    wire [39:0] eff_wdata = dbg_we ? dbg_wdata : wdata;

    assign slink_top    = (slink_sp == 4'd0) ? W0 : slink_stk[slink_sp[2:0] - 3'd1];
    assign dbg_slink_sp = slink_sp;

    assign rdata1    = (raddr1 == 5'd0 || raddr1 > 5'd26)       ? W0 : ((raddr1 == 5'd5)    ? slink_top : regs[raddr1]);
    assign rdata2    = (raddr2 == 5'd0 || raddr2 > 5'd26)       ? W0 : ((raddr2 == 5'd5)    ? slink_top : regs[raddr2]);
    assign dbg_rdata = (dbg_raddr == 5'd0 || dbg_raddr > 5'd26) ? W0 : ((dbg_raddr == 5'd5) ? slink_top : regs[dbg_raddr]);

    always @(posedge clk) begin
        if (eff_we && eff_waddr >= 5'd1 && eff_waddr <= 5'd26) regs[eff_waddr] <= eff_wdata;
        if (eff_we && eff_waddr == 5'd5) slink_stk[(slink_sp == 4'd0) ? 3'd0 : (slink_sp[2:0] - 3'd1)] <= eff_wdata;
        else if (slink_push && slink_sp < 4'd8) slink_stk[slink_sp[2:0]] <= slink_wdata;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) slink_sp <= 4'd0;
        else if (dbg_we && dbg_waddr == 5'd31) slink_sp <= 4'd0;
        else if (eff_we && eff_waddr == 5'd5 && slink_sp == 4'd0) slink_sp <= 4'd1;
        else if (slink_push && slink_sp < 4'd8) slink_sp <= slink_sp + 4'd1;
        else if (slink_pop && slink_sp > 4'd0)  slink_sp <= slink_sp - 4'd1;
    end
endmodule
`default_nettype wire
