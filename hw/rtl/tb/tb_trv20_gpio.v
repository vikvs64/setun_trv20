/**
 * @file tb_trv20_gpio.v
 * @brief Самопроверяемый тестбенч для нативного контроллера GPIO (trv20_gpio).
 */
`timescale 1ns / 1ps
`default_nettype none

module tb_trv20_gpio;
    reg         clk = 1'b0;
    reg         rst_n = 1'b0;
    reg  [39:0] tbus_out = 40'h55_5555_5555;
    wire [39:0] tbus_in;
    wire [3:0]  tbus_err;
    reg         tbus_as = 1'b0;
    reg         tbus_we = 1'b0;
    reg         tbus_valid = 1'b0;
    wire        tbus_ready;
    wire [39:0] gpio_out;
    reg  [39:0] gpio_in = 40'h55_5555_5555;
    wire        irq;

    always #5 clk = ~clk;

    trv20_gpio dut (
        .clk(clk), .rst_n(rst_n),
        .tbus_out(tbus_out), .tbus_in(tbus_in), .tbus_err(tbus_err),
        .tbus_as(tbus_as), .tbus_we(tbus_we), .tbus_valid(tbus_valid), .tbus_ready(tbus_ready),
        .gpio_out(gpio_out), .gpio_in(gpio_in), .irq(irq)
    );

    task tbus_write(input [39:0] addr, input [39:0] data, output [3:0] err);
        begin
            @(posedge clk);
            tbus_out <= addr; tbus_as <= 1'b1; tbus_we <= 1'b1; tbus_valid <= 1'b1;
            @(posedge clk); while (!tbus_ready) @(posedge clk);
            tbus_out <= data; tbus_as <= 1'b0;
            @(posedge clk); while (!tbus_ready) @(posedge clk);
            err = tbus_err;
            @(posedge clk);
            tbus_valid <= 1'b0; tbus_out <= 40'h55_5555_5555;
        end
    endtask

    task tbus_read(input [39:0] addr, output [39:0] data, output [3:0] err);
        begin
            @(posedge clk);
            tbus_out <= addr; tbus_as <= 1'b1; tbus_we <= 1'b0; tbus_valid <= 1'b1;
            @(posedge clk); while (!tbus_ready) @(posedge clk);
            tbus_as <= 1'b0;
            @(posedge clk); while (!tbus_ready) @(posedge clk);
            data = tbus_in; err = tbus_err;
            @(posedge clk);
            tbus_valid <= 1'b0;
        end
    endtask

    reg [39:0] rdata;
    reg [3:0]  rerr;
    initial begin
        #25 rst_n = 1'b1;
        @(posedge clk);
        if (gpio_out !== 40'h55_5555_5555 || irq !== 1'b0) begin $display("FAIL: reset state"); $finish; end

        // 1. Запись/чтение OUT (+0)
        tbus_write(40'hA0_0000_0055, 40'h55_5555_5556, rerr);
        tbus_read (40'hA0_0000_0055, rdata, rerr);
        if (rerr !== 4'd0 || gpio_out !== 40'h55_5555_5556 || rdata !== 40'h55_5555_5556) begin $display("FAIL: OUT rw"); $finish; end

        // 2. Попытка записи в R/O регистр IN (+1) -> ожидаем tbus_err=1
        tbus_write(40'hA0_0000_0056, 40'h55_5555_5554, rerr);
        if (rerr !== 4'd1) begin $display("FAIL: IN write protection"); $finish; end

        // 3. Изменение входа при запрещённой маске -> irq не взводится
        @(posedge clk) gpio_in <= 40'h55_5555_5554;
        @(posedge clk) @(posedge clk);
        if (irq !== 1'b0) begin $display("FAIL: masked irq triggered"); $finish; end

        // 4. Разрешение прерывания по триту 0 в MASK (+2), изменение входа -> irq=1, чтение IN -> irq=0
        tbus_write(40'hA0_0000_0057, 40'h55_5555_5556, rerr);
        @(posedge clk) gpio_in <= 40'h55_5555_5556;
        @(posedge clk) @(posedge clk);
        if (irq !== 1'b1) begin $display("FAIL: unmasked irq did not trigger"); $finish; end

        tbus_read(40'hA0_0000_0056, rdata, rerr);
        @(posedge clk);
        if (rdata !== 40'h55_5555_5556 || irq !== 1'b0) begin $display("FAIL: IN read or irq clear"); $finish; end

        $display("PASS: tb_trv20_gpio");
        $finish;
    end
endmodule
`default_nettype wire
