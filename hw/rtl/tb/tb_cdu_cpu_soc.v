/**
 * @file tb_cdu_cpu_soc.v
 * @brief Интеграционный тестбенч подсистемы CDU (девятеричный CLI) + T-Bus Adapter + CPU TRV20.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Верификационное окружение полной связки отладчика, шинного моста и ядра CPU. */
module tb_cdu_cpu_soc;
    reg clk = 0, rst_n = 0; always #5 clk = ~clk;
    wire [7:0] rx_d, tx_d; wire rx_v, rx_r, tx_v, tx_r;
    wire [31:0] c_wd, c_rd, t_aw, t_wd, t_ar, t_rd;
    wire [6:0] c_aw, c_ar; wire [3:0] c_ws, t_ws, t_err, cdu_err;
    wire [1:0] c_br, c_rr, t_br, t_rr;
    wire c_awv, c_awr, c_wv, c_wr, c_bv, c_brdy, c_arv, c_arr, c_rv, c_rrdy;
    wire t_awv, t_awr, t_wv, t_wr, t_bv, t_brdy, t_arv, t_arr, t_rv, t_rrdy;
    wire [39:0] tb_out, tb_in, cdu_out, cdu_in;
    wire tb_as, tb_we, tb_v, tb_r, cdu_as, cdu_we, cdu_v, cdu_r, rst_cpu_n, hb;

    // Поведенческая блочная память (инициализирована троичным нулём 0x79797979)
    reg [31:0] bram [0:255]; integer i;
    initial for (i=0; i<256; i=i+1) bram[i] = 32'h79797979;
    assign t_awr=1; assign t_wr=1; assign t_br=0; assign t_arr=1; assign t_rr=0;
    reg t_bv_r=0, t_rv_r=0; reg [31:0] t_rd_r=0; assign t_bv=t_bv_r; assign t_rv=t_rv_r; assign t_rd=t_rd_r;
    always @(posedge clk) begin
        if (t_awv && t_wv) begin bram[t_aw[9:2]] <= t_wd; t_bv_r <= 1; end else if (t_brdy) t_bv_r <= 0;
        if (t_arv) begin t_rd_r <= bram[t_ar[9:2]]; t_rv_r <= 1; end else if (t_rrdy) t_rv_r <= 0;
    end

    trv20_cdu u_cdu (
        .clk(clk), .rst_sys_n(rst_n), .rst_cpu_n(rst_cpu_n), .heartbeat_led(hb),
        .s_axis_rx_tdata(rx_d), .s_axis_rx_tvalid(rx_v), .s_axis_rx_tready(rx_r),
        .m_axis_tx_tdata(tx_d), .m_axis_tx_tvalid(tx_v), .m_axis_tx_tready(tx_r),
        .cdu_tbus_out(cdu_out), .cdu_tbus_in(cdu_in), .cdu_tbus_err(cdu_err),
        .cdu_tbus_as(cdu_as), .cdu_tbus_we(cdu_we), .cdu_tbus_valid(cdu_v), .cdu_tbus_ready(cdu_r),
        .m_cpu_awaddr(c_aw), .m_cpu_awvalid(c_awv), .m_cpu_awready(c_awr), .m_cpu_wdata(c_wd), .m_cpu_wstrb(c_ws), .m_cpu_wvalid(c_wv), .m_cpu_wready(c_wr),
        .m_cpu_bresp(c_br), .m_cpu_bvalid(c_bv), .m_cpu_bready(c_brdy), .m_cpu_araddr(c_ar), .m_cpu_arvalid(c_arv), .m_cpu_arready(c_arr),
        .m_cpu_rdata(c_rd), .m_cpu_rresp(c_rr), .m_cpu_rvalid(c_rv), .m_cpu_rready(c_rrdy)
    );
    trv20_tbus_adapter u_tbus (
        .clk(clk), .rst_n(rst_n), .tbus_out(tb_out), .tbus_in(tb_in), .tbus_err(t_err), .tbus_as(tb_as), .tbus_we(tb_we), .tbus_valid(tb_v), .tbus_ready(tb_r),
        .cdu_tbus_out(cdu_out), .cdu_tbus_in(cdu_in), .cdu_tbus_err(cdu_err), .cdu_tbus_as(cdu_as), .cdu_tbus_we(cdu_we), .cdu_tbus_valid(cdu_v), .cdu_tbus_ready(cdu_r),
        .m_axi_awaddr(t_aw), .m_axi_awvalid(t_awv), .m_axi_awready(t_awr), .m_axi_wdata(t_wd), .m_axi_wvalid(t_wv), .m_axi_wready(t_wr),
        .m_axi_bresp(t_br), .m_axi_bvalid(t_bv), .m_axi_bready(t_brdy), .m_axi_araddr(t_ar), .m_axi_arvalid(t_arv), .m_axi_arready(t_arr),
        .m_axi_rdata(t_rd), .m_axi_rresp(t_rr), .m_axi_rvalid(t_rv), .m_axi_rready(t_rrdy)
    );
    trv20_cpu u_cpu (
        .ap_clk(clk), .ap_rst_n(rst_cpu_n), .s_axi_dbg_AWADDR(c_aw), .s_axi_dbg_AWVALID(c_awv), .s_axi_dbg_AWREADY(c_awr),
        .s_axi_dbg_WDATA(c_wd), .s_axi_dbg_WSTRB(c_ws), .s_axi_dbg_WVALID(c_wv), .s_axi_dbg_WREADY(c_wr),
        .s_axi_dbg_BRESP(c_br), .s_axi_dbg_BVALID(c_bv), .s_axi_dbg_BREADY(c_brdy), .s_axi_dbg_ARADDR(c_ar), .s_axi_dbg_ARVALID(c_arv), .s_axi_dbg_ARREADY(c_arr),
        .s_axi_dbg_RDATA(c_rd), .s_axi_dbg_RRESP(c_rr), .s_axi_dbg_RVALID(c_rv), .s_axi_dbg_RREADY(c_rrdy),
        .tbus_out(tb_out), .tbus_in(tb_in), .tbus_err(t_err), .tbus_as(tb_as), .tbus_we(tb_we), .tbus_valid(tb_v), .tbus_ready(tb_r)
    );

    reg [7:0] rx_d_r=0; reg rx_v_r=0; assign rx_d=rx_d_r; assign rx_v=rx_v_r; assign tx_r=1;
    always @(posedge clk) if (tx_v && tx_r) $write("%c", tx_d);

    reg [9:0] dec_lut [0:255];
    initial $readmemh("tbus_dec_lut.mem", dec_lut);
    function [8*10-1:0] u32_to_nonary(input [31:0] u);
        reg [39:0] w; integer k; reg [3:0] n;
        begin
            w = {dec_lut[u[31:24]], dec_lut[u[23:16]], dec_lut[u[15:8]], dec_lut[u[7:0]]};
            for (k = 0; k < 10; k = k + 1) begin
                n = w[k*4 +: 4];
                u32_to_nonary[k*8 +: 8] = 8'd48 + {4'd0, (n[3:2] * 4'd3) + {2'b00, n[1:0]}};
            end
        end
    endfunction

    task send_str(input [8*80-1:0] s); integer idx; reg [7:0] ch; begin for (idx=79; idx>=0; idx=idx-1) begin ch=s[idx*8 +: 8]; if (ch!=0) begin @(posedge clk); rx_d_r<=ch; rx_v_r<=1; @(posedge clk); while (!rx_r) @(posedge clk); rx_v_r<=0; end end end endtask

    initial begin
        #50 rst_n=1; #200; send_str({"\n"}); #2000; send_str({"?\n"}); #5000; send_str({"T\n"}); #2000;
        send_str({"WM 0 ", u32_to_nonary(32'hAB1B7988), " ", u32_to_nonary(32'hAB367994), " ", u32_to_nonary(32'hA21C1679), " ", u32_to_nonary(32'hF1797979), "\n"});
        #25000; send_str({"DM 0 4\n"}); #25000; send_str({"R\n"}); #20000; send_str({"I\n"}); #10000; send_str({"DR\n"}); #40000;
        $display("\n=== ИТОГ ПРОВЕРКИ: a0=0x%010X (ожид 0x5555555601), a1=0x%010X (ожид 0x5555555595), halted=%b ===", u_cpu.regs[1], u_cpu.regs[2], u_cpu.halted);
        $finish;
    end
endmodule
`default_nettype wire
