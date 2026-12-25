/**
 * @file tb_trv20_uart.v
 * @brief Самопроверяемый тестбенч для нативного контроллера UART (trv20_uart).
 */
`timescale 1ns / 1ps
`default_nettype none

module tb_trv20_uart;
    reg clk = 0, rst_n = 0, tbus_as = 0, tbus_we = 0, tbus_valid = 0;
    reg [39:0] tbus_out = 40'h55_5555_5555;
    wire [39:0] tbus_in; wire [3:0] tbus_err; wire tbus_ready, uart_line, irq;
    always #5 clk = ~clk;

    trv20_uart #(.CLK_FREQ(1600000), .BAUD(100000)) dut (
        .clk(clk), .rst_n(rst_n), .tbus_out(tbus_out), .tbus_in(tbus_in), .tbus_err(tbus_err),
        .tbus_as(tbus_as), .tbus_we(tbus_we), .tbus_valid(tbus_valid), .tbus_ready(tbus_ready),
        .uart_rxd(uart_line), .uart_txd(uart_line), .irq(irq)
    );

    task tbus_wr(input [39:0] a, input [39:0] d, output [3:0] e);
        begin
            @(posedge clk); tbus_out <= a; tbus_as <= 1; tbus_we <= 1; tbus_valid <= 1;
            @(posedge clk); while (!tbus_ready) @(posedge clk);
            tbus_out <= d; tbus_as <= 0;
            @(posedge clk); while (!tbus_ready) @(posedge clk);
            e = tbus_err; @(posedge clk); tbus_valid <= 0;
        end
    endtask

    task tbus_rd(input [39:0] a, output [39:0] d, output [3:0] e);
        begin
            @(posedge clk); tbus_out <= a; tbus_as <= 1; tbus_we <= 0; tbus_valid <= 1;
            @(posedge clk); while (!tbus_ready) @(posedge clk);
            tbus_as <= 0;
            @(posedge clk); while (!tbus_ready) @(posedge clk);
            d = tbus_in; e = tbus_err; @(posedge clk); tbus_valid <= 0;
        end
    endtask

    reg [39:0] rd; reg [3:0] er;
    initial begin
        #25 rst_n = 1; @(posedge clk);
        if (irq !== 0) begin $display("FAIL: init irq"); $finish; end
        tbus_wr(40'hA0_0000_0097, 40'h55_5555_555A, er); // CTL: rx_irq_en='+', tx_irq_en='+' -> irq=1
        @(posedge clk); if (irq !== 1) begin $display("FAIL: tx_empty irq"); $finish; end
        tbus_wr(40'hA0_0000_0095, 40'h55_5555_5204, er); // TX: 6-trit(255 = 0xFF = 12'h204)
        #3000;
        tbus_rd(40'hA0_0000_0096, rd, er); // RX: ожидаем [39:38]=2'b10 и [11:0]=12'h204
        if (er !== 0 || rd[39:38] !== 2'b10 || rd[11:0] !== 12'h204) begin $display("FAIL: rx=%h", rd); $finish; end
        tbus_rd(40'hA0_0000_0096, rd, er); // Повторное чтение пустого RX: [39:38]=2'b01
        if (rd[39:38] !== 2'b01) begin $display("FAIL: empty flag"); $finish; end
        $display("PASS: tb_trv20_uart"); $finish;
    end
endmodule
`default_nettype wire
