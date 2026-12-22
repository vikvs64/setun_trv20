/**
 * @file tb_tbus_adapter.v
 * @brief Тестбенч адаптера-моста T-Bus-20 <-> AXI4-Lite (проверка STORE, LOAD и ошибок тритов).
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Верификационное окружение для модуля trv20_tbus_adapter. */
module tb_tbus_adapter;
    reg         clk = 1'b0;
    reg         rst_n = 1'b0;
    always #5 clk = ~clk;

    reg  [39:0] tbus_out = 40'h55_5555_5555;
    wire [39:0] tbus_in;
    wire [3:0]  tbus_err;
    reg         tbus_as = 1'b0;
    reg         tbus_we = 1'b0;
    reg         tbus_valid = 1'b0;
    wire        tbus_ready;

    wire [31:0] awaddr, wdata, araddr;
    wire [2:0]  awprot, arprot;
    wire [3:0]  wstrb;
    wire        awvalid, wvalid, bready, arvalid, rready;
    reg         awready = 1'b1, wready = 1'b1, bvalid = 1'b0;
    reg  [1:0]  bresp = 2'b00, rresp = 2'b00;
    reg         arready = 1'b1, rvalid = 1'b0;
    reg  [31:0] rdata = 32'h79797979;

    trv20_tbus_adapter dut (
        .clk(clk), .rst_n(rst_n),
        .tbus_out(tbus_out), .tbus_in(tbus_in), .tbus_err(tbus_err),
        .tbus_as(tbus_as), .tbus_we(tbus_we), .tbus_valid(tbus_valid), .tbus_ready(tbus_ready),
        .m_axi_awaddr(awaddr), .m_axi_awprot(awprot), .m_axi_awvalid(awvalid), .m_axi_awready(awready),
        .m_axi_wdata(wdata), .m_axi_wstrb(wstrb), .m_axi_wvalid(wvalid), .m_axi_wready(wready),
        .m_axi_bresp(bresp), .m_axi_bvalid(bvalid), .m_axi_bready(bready),
        .m_axi_araddr(araddr), .m_axi_arprot(arprot), .m_axi_arvalid(arvalid), .m_axi_arready(arready),
        .m_axi_rdata(rdata), .m_axi_rresp(rresp), .m_axi_rvalid(rvalid), .m_axi_rready(rready)
    );

    // Упрощённая поведенческая модель ведомого устройства AXI4-Lite Slave
    reg [31:0] captured_awaddr, captured_wdata;
    always @(posedge clk) begin
        if (awvalid && awready) captured_awaddr <= awaddr;
        if (wvalid  && wready)  begin captured_wdata <= wdata; bvalid <= 1'b1; end
        else if (bvalid && bready) bvalid <= 1'b0;
        if (arvalid && arready) begin rdata <= 32'h79797995; rvalid <= 1'b1; end
        else if (rvalid && rready) rvalid <= 1'b0;
    end

    initial begin
        #25 rst_n = 1'b1; #10;

        // 1. Запись (STORE): Addr = +1 (0x5555555556 -> 0x7979797A), Data = +22 (0x5555555596 -> 0x79797995)
        @(posedge clk); tbus_out <= 40'h55_5555_5556; tbus_as <= 1'b1; tbus_we <= 1'b1; tbus_valid <= 1'b1;
        do @(posedge clk); while (!tbus_ready);
        tbus_out <= 40'h55_5555_5596; tbus_as <= 1'b0; tbus_valid <= 1'b1;
        do @(posedge clk); while (!tbus_ready);
        tbus_valid <= 1'b0; #10;
        if (captured_awaddr !== 32'h7979797A || captured_wdata !== 32'h79797995) begin
            $display("FAIL STORE: awaddr=%h wdata=%h", captured_awaddr, captured_wdata); $finish;
        end

        // 2. Чтение (LOAD): Addr = +1 -> AXI возвращает 0x79797995 -> ожидаем tbus_in = 0x5555555596
        @(posedge clk); tbus_out <= 40'h55_5555_5556; tbus_as <= 1'b1; tbus_we <= 1'b0; tbus_valid <= 1'b1;
        do @(posedge clk); while (!tbus_ready);
        tbus_as <= 1'b0;
        do @(posedge clk); while (!tbus_ready);
        tbus_valid <= 1'b0; #10;
        if (tbus_in !== 40'h55_5555_5596 || tbus_err !== 4'b0000) begin
            $display("FAIL LOAD: tbus_in=%h err=%b", tbus_in, tbus_err); $finish;
        end

        // 3. Проверка обнаружения невалидного кода трита 2'b11 в младшем трайте
        @(posedge clk); tbus_out <= 40'h55_5555_5557; tbus_as <= 1'b1; tbus_we <= 1'b0; tbus_valid <= 1'b1;
        do @(posedge clk); while (!tbus_ready);
        tbus_valid <= 1'b0; #10;
        if (tbus_err !== 4'b0001) begin
            $display("FAIL ERR DETECT: expected 0001, got %b", tbus_err); $finish;
        end

        $display("PASS: trv20_tbus_adapter (2xENC_BRAM + 4xDEC_BRAM + AXI4-Lite) verified!");
        $finish;
    end
endmodule
`default_nettype wire
