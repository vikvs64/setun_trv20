`timescale 1ns / 1ps
`default_nettype none

module tb_cdu_cpu_soc;
    reg clk = 0; always #5 clk = ~clk;
    reg rst_sys_n = 0;
    wire rst_cpu_n, hb_led, rx_rdy, tx_val;
    reg [7:0] rx_dat = 0; reg rx_val = 0;
    wire [7:0] tx_dat;

    wire [31:0] m_awaddr, m_wdata, m_araddr; reg [31:0] m_rdata = 0;
    wire [3:0] m_wstrb; wire m_awval, m_wval, m_bready, m_arval, m_rready;
    reg m_awrdy = 1, m_wrdy = 1, m_bval = 0, m_arrdy = 1, m_rval = 0;

    wire [6:0] c_awaddr, c_araddr; wire [31:0] c_wdata, c_rdata; wire [3:0] c_wstrb;
    wire c_awval, c_wval, c_bready, c_bval, c_arval, c_rready, c_rval, c_awrdy, c_wrdy, c_arrdy;
    wire [1:0] c_bresp, c_rresp;

    wire [39:0] tbus_out, tbus_in; wire [3:0] tbus_err;
    wire tbus_as, tbus_we, tbus_val, tbus_rdy;
    wire [31:0] c_mem_awaddr, c_mem_wdata, c_mem_araddr; wire [3:0] c_mem_wstrb;
    wire c_mem_awval, c_mem_wval, c_mem_bready, c_mem_arval, c_mem_rready;
    wire [31:0] a_mem_awaddr, a_mem_wdata, a_mem_araddr; wire [3:0] a_mem_wstrb; wire [2:0] a_awp, a_arp;
    wire a_mem_awval, a_mem_wval, a_mem_bready, a_mem_arval, a_mem_rready;

    reg [31:0] bram [0:255];
    integer idx;
    initial for (idx=0; idx<256; idx=idx+1) bram[idx] = 32'h79797979;

    // Простой арбитр BRAM между CDU и T-Bus адаптером
    wire use_cdu = c_mem_awval || c_mem_arval;
    wire [31:0] b_aw = use_cdu ? c_mem_awaddr : a_mem_awaddr;
    wire [31:0] b_wd = use_cdu ? c_mem_wdata  : a_mem_wdata;
    wire        b_wv = use_cdu ? (c_mem_awval && c_mem_wval) : (a_mem_awval && a_mem_wval);
    wire [31:0] b_ar = use_cdu ? c_mem_araddr : a_mem_araddr;
    wire        b_av = use_cdu ? c_mem_arval  : a_mem_arval;

    wire b_rready = use_cdu ? c_mem_rready : a_mem_rready;
    wire b_bready = use_cdu ? c_mem_bready : a_mem_bready;
    always @(posedge clk) begin
        m_bval <= b_wv; if (b_wv) bram[b_aw[9:2]] <= b_wd;
        m_rval <= b_av; if (b_av) m_rdata <= bram[b_ar[9:2]];
    end
    trv20_cdu u_cdu (
        .clk(clk), .rst_sys_n(rst_sys_n), .rst_cpu_n(rst_cpu_n), .heartbeat_led(hb_led),
        .s_axis_rx_tdata(rx_dat), .s_axis_rx_tvalid(rx_val), .s_axis_rx_tready(rx_rdy),
        .m_axis_tx_tdata(tx_dat), .m_axis_tx_tvalid(tx_val), .m_axis_tx_tready(1'b1),
        .m_axi_mem_awaddr(c_mem_awaddr), .m_axi_mem_awvalid(c_mem_awval), .m_axi_mem_awready(1'b1),
        .m_axi_mem_wdata(c_mem_wdata), .m_axi_mem_wstrb(c_mem_wstrb), .m_axi_mem_wvalid(c_mem_wval), .m_axi_mem_wready(1'b1),
        .m_axi_mem_bresp(2'b00), .m_axi_mem_bvalid(m_bval), .m_axi_mem_bready(c_mem_bready),
        .m_axi_mem_araddr(c_mem_araddr), .m_axi_mem_arvalid(c_mem_arval), .m_axi_mem_arready(1'b1),
        .m_axi_mem_rdata(m_rdata), .m_axi_mem_rresp(2'b00), .m_axi_mem_rvalid(m_rval), .m_axi_mem_rready(c_mem_rready),
        .m_cpu_awaddr(c_awaddr), .m_cpu_awvalid(c_awval), .m_cpu_awready(c_awrdy),
        .m_cpu_wdata(c_wdata), .m_cpu_wstrb(c_wstrb), .m_cpu_wvalid(c_wval), .m_cpu_wready(c_wrdy),
        .m_cpu_bresp(c_bresp), .m_cpu_bvalid(c_bval), .m_cpu_bready(c_bready),
        .m_cpu_araddr(c_araddr), .m_cpu_arvalid(c_arval), .m_cpu_arready(c_arrdy),
        .m_cpu_rdata(c_rdata), .m_cpu_rresp(c_rresp), .m_cpu_rvalid(c_rval), .m_cpu_rready(c_rready)
    );
    trv20_tbus_adapter u_adp (
        .clk(clk), .rst_n(rst_cpu_n), .tbus_out(tbus_out), .tbus_in(tbus_in), .tbus_err(tbus_err),
        .tbus_as(tbus_as), .tbus_we(tbus_we), .tbus_valid(tbus_val), .tbus_ready(tbus_rdy),
        .m_axi_awaddr(a_mem_awaddr), .m_axi_awprot(a_awp), .m_axi_awvalid(a_mem_awval), .m_axi_awready(!use_cdu),
        .m_axi_wdata(a_mem_wdata), .m_axi_wstrb(a_mem_wstrb), .m_axi_wvalid(a_mem_wval), .m_axi_wready(!use_cdu),
        .m_axi_bresp(2'b00), .m_axi_bvalid(m_bval), .m_axi_bready(a_mem_bready),
        .m_axi_araddr(a_mem_araddr), .m_axi_arprot(a_arp), .m_axi_arvalid(a_mem_arval), .m_axi_arready(!use_cdu),
        .m_axi_rdata(m_rdata), .m_axi_rresp(2'b00), .m_axi_rvalid(m_rval), .m_axi_rready(a_mem_rready)
    );
    trv20_cpu u_cpu (
        .ap_clk(clk), .ap_rst_n(rst_cpu_n),
        .s_axi_dbg_AWADDR(c_awaddr), .s_axi_dbg_AWVALID(c_awval), .s_axi_dbg_AWREADY(c_awrdy),
        .s_axi_dbg_WDATA(c_wdata), .s_axi_dbg_WSTRB(c_wstrb), .s_axi_dbg_WVALID(c_wval), .s_axi_dbg_WREADY(c_wrdy),
        .s_axi_dbg_BRESP(c_bresp), .s_axi_dbg_BVALID(c_bval), .s_axi_dbg_BREADY(c_bready),
        .s_axi_dbg_ARADDR(c_araddr), .s_axi_dbg_ARVALID(c_arval), .s_axi_dbg_ARREADY(c_arrdy),
        .s_axi_dbg_RDATA(c_rdata), .s_axi_dbg_RRESP(c_rresp), .s_axi_dbg_RVALID(c_rval), .s_axi_dbg_RREADY(c_rready),
        .tbus_out(tbus_out), .tbus_in(tbus_in), .tbus_err(tbus_err), .tbus_as(tbus_as), .tbus_we(tbus_we), .tbus_valid(tbus_val), .tbus_ready(tbus_rdy)
    );

    always @(posedge clk) if (tx_val) $write("%c", tx_dat);

    task send_cmd(input [0:127*8-1] s);
        integer j;
        begin
            $write("\n>>> CMD: ");
            for (j=0; j<127; j=j+1) if (s[j*8 +: 8] != 8'd0) begin
                if (s[j*8 +: 8] == 8'h0D) $write("<Enter>");
                else if (s[j*8 +: 8] == 8'h0A) $write("\n");
                else $write("%c", s[j*8 +: 8]);
                @(posedge clk); while (!rx_rdy) @(posedge clk);
                rx_dat <= s[j*8 +: 8]; rx_val <= 1; @(posedge clk); rx_val <= 0;
            end
            $display("");
        end
    endtask

    wire signed [31:0] dec_a0, dec_a1;
    trv20_word20_to_s32 u_chk_a0 (.w20(u_cpu.regs[1]), .val(dec_a0));
    trv20_word20_to_s32 u_chk_a1 (.w20(u_cpu.regs[2]), .val(dec_a1));
    always @(posedge clk) if (u_cpu.st == 3'd3) $display("[EX] pc=0x%010X ir=0x%010X op=%0d rd=%0d rs1=%0d rs2=%0d a0=%0d a1=%0d", u_cpu.pc, u_cpu.ir, u_cpu.op, u_cpu.rd, u_cpu.rs1, u_cpu.rs2, dec_a0, dec_a1);

    initial begin
        $display("=== СТАРТ СИМУЛЯЦИИ SoC (CDU v2 + trv20_cpu + T-Bus + BRAM) ===");
        $display("Программа в памяти:");
        $display("  [0] 0xAB1B7988 : ADDI a0, zero, 15");
        $display("  [1] 0xAB367994 : ADDI a1, zero, 27");
        $display("  [2] 0xA21C1679 : ADD  a0, a0, a1");
        $display("  [3] 0xF1797979 : ECALL");
        #30 rst_sys_n = 1; #100;
        send_cmd(8'h0D); #2000;
        send_cmd("?"); #8000;
        send_cmd("T"); #2000;
        send_cmd({"WM 0 AB1B7988 AB367994 A21C1679 F1797979", 8'h0A}); #25000;
        send_cmd({"DM 0 4", 8'h0A}); #15000;
        send_cmd("R"); #10000;
        send_cmd("I"); #5000;
        send_cmd({"DR", 8'h0A}); #80000;
        $display("\n=== ИТОГ ПРОВЕРКИ ===");
        $display("  a0 (t1) = %0d (ожидалось 42), raw40=0x%010X", dec_a0, u_cpu.regs[1]);
        $display("  a1 (t2) = %0d (ожидалось 27), raw40=0x%010X", dec_a1, u_cpu.regs[2]);
        $display("  halted  = %b (ожидалось 1)", u_cpu.halted);
        $finish;
    end
endmodule
`default_nettype wire
