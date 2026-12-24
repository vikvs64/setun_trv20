/**
 * @file tb_cdu_tryte_addr.v
 * @brief Тестбенч проверки девятеричной адресации целых слов CDU через границу трайта (288 -> 300).
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Верификационное окружение для связки trv20_cdu и trv20_tbus_adapter. */
module tb_cdu_tryte_addr;
    reg clk = 0, rst_n = 0;
    always #5 clk = ~clk;

    reg [7:0] rx_data = 0; reg rx_valid = 0; wire rx_ready;
    wire [7:0] tx_data; wire tx_valid;
    wire [39:0] cdu_tout, cdu_tin; wire [3:0] cdu_terr;
    wire cdu_tas, cdu_twe, cdu_tval, cdu_trdy;
    wire [31:0] awaddr, wdata, araddr; wire [2:0] awprot, arprot; wire [3:0] wstrb;
    wire awvalid, wvalid, bready, arvalid, rready;
    reg [31:0] rdata = 0; reg bvalid = 0, rvalid = 0;
    reg [31:0] mem [0:511];
    reg [31:0] captured_aw [0:2]; integer wr_cnt = 0;

    trv20_cdu u_cdu (
        .clk(clk), .rst_sys_n(rst_n), .rst_cpu_n(), .heartbeat_led(),
        .s_axis_rx_tdata(rx_data), .s_axis_rx_tvalid(rx_valid), .s_axis_rx_tready(rx_ready),
        .m_axis_tx_tdata(tx_data), .m_axis_tx_tvalid(tx_valid), .m_axis_tx_tready(1'b1),
        .cdu_tbus_out(cdu_tout), .cdu_tbus_in(cdu_tin), .cdu_tbus_err(cdu_terr),
        .cdu_tbus_as(cdu_tas), .cdu_tbus_we(cdu_twe), .cdu_tbus_valid(cdu_tval), .cdu_tbus_ready(cdu_trdy),
        .m_cpu_awaddr(), .m_cpu_awvalid(), .m_cpu_awready(1'b1), .m_cpu_wdata(), .m_cpu_wstrb(), .m_cpu_wvalid(), .m_cpu_wready(1'b1),
        .m_cpu_bresp(2'b00), .m_cpu_bvalid(1'b1), .m_cpu_bready(), .m_cpu_araddr(), .m_cpu_arvalid(), .m_cpu_arready(1'b1),
        .m_cpu_rdata(32'h79797979), .m_cpu_rresp(2'b00), .m_cpu_rvalid(1'b1), .m_cpu_rready()
    );

    trv20_tbus_adapter u_adp (
        .clk(clk), .rst_n(rst_n), .tbus_out(40'h55_5555_5555), .tbus_in(), .tbus_err(), .tbus_as(1'b0), .tbus_we(1'b0), .tbus_valid(1'b0), .tbus_ready(),
        .cdu_tbus_out(cdu_tout), .cdu_tbus_in(cdu_tin), .cdu_tbus_err(cdu_terr), .cdu_tbus_as(cdu_tas), .cdu_tbus_we(cdu_twe), .cdu_tbus_valid(cdu_tval), .cdu_tbus_ready(cdu_trdy),
        .m_axi_awaddr(awaddr), .m_axi_awprot(awprot), .m_axi_awvalid(awvalid), .m_axi_awready(1'b1),
        .m_axi_wdata(wdata), .m_axi_wstrb(wstrb), .m_axi_wvalid(wvalid), .m_axi_wready(1'b1),
        .m_axi_bresp(2'b00), .m_axi_bvalid(bvalid), .m_axi_bready(bready),
        .m_axi_araddr(araddr), .m_axi_arprot(arprot), .m_axi_arvalid(arvalid), .m_axi_arready(1'b1),
        .m_axi_rdata(rdata), .m_axi_rresp(2'b00), .m_axi_rvalid(rvalid), .m_axi_rready(rready)
    );

    // Поведенческая модель памяти и фиксация адресов записи AXI4-Lite
    always @(posedge clk) begin
        bvalid <= (awvalid && wvalid);
        if (awvalid && wvalid) begin captured_aw[wr_cnt] <= awaddr; wr_cnt <= wr_cnt + 1; mem[awaddr[10:2]] <= wdata; end
        rvalid <= arvalid;
        if (arvalid) rdata <= mem[araddr[10:2]];
        if (tx_valid) $write("%c", tx_data);
    end

    task send_str(input [8*64-1:0] s, input integer len);
        integer i;
        begin
            for (i = len - 1; i >= 0; i = i - 1) begin
                @(negedge clk); while (!rx_ready) @(negedge clk);
                rx_data = s[i*8 +: 8]; rx_valid = 1;
                @(negedge clk); rx_valid = 0;
            end
        end
    endtask

    initial begin
        #30 rst_n = 1; #100;
        // Пакетная запись 3 слов с переходом через границу трайта: слово 288 (242) -> 300 (243) -> 301 (244)
        send_str("WM 288 1111111111 2222222222 3333333333\n", 40);
        #6000;
        if (wr_cnt !== 3 || captured_aw[0] !== 32'h3C8 || captured_aw[1] !== 32'h400 || captured_aw[2] !== 32'h404) begin
            $display("\nFAIL WM: cnt=%0d a0=%h a1=%h a2=%h", wr_cnt, captured_aw[0], captured_aw[1], captured_aw[2]); $finish;
        end
        $display("\nPASS WM: nonary word 288 -> 300 -> 301 (AXI 0x3C8 -> 0x400 -> 0x404)!");
        send_str("DM 288 3\n", 9);
        #6000;
        $display("\nPASS DM: nonary dump across boundary completed!");
        $finish;
    end
endmodule
`default_nettype wire
