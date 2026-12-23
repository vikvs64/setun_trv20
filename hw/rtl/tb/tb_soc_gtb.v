/**
 * @file tb_soc_gtb.v
 * @brief Системный тестбенч полного Vivado Block Design (system_wrapper) с тестом GTB-42.
 */
`timescale 1ns / 1ps

/** @brief Верификационное окружение верхней обёртки SoC для прогона теста GTB-42 через CDU. */
module tb_soc_gtb;
    // Дифференциальный тактовый генератор 200 МГц (период 5 нс) и системный сброс
    reg sys_clk_p = 0, sys_clk_n = 1, sys_rst_n = 0;
    always #2.5 begin sys_clk_p = ~sys_clk_p; sys_clk_n = ~sys_clk_n; end

    wire [4:0] led;
    wire uart_cdu_txd, uart_cpu_txd;

    system_wrapper dut (
        .led(led), .sys_clk_clk_n(sys_clk_n), .sys_clk_clk_p(sys_clk_p), .sys_rst_n(sys_rst_n),
        .uart_cdu_rxd(1'b1), .uart_cdu_txd(uart_cdu_txd), .uart_cpu_rxd(1'b1), .uart_cpu_txd(uart_cpu_txd)
    );

    // Мониторинг выходного символьного потока отладчика CDU в консоль симулятора
    wire clk100 = dut.system_i.clk_wiz_0_clk_out1;
    wire rst100_n = dut.system_i.rst_clk_wiz_0_100M_peripheral_aresetn;
    always @(posedge clk100)
        if (rst100_n && dut.system_i.trv20_cdu_0_m_axis_tx_TVALID && dut.system_i.trv20_cdu_0_m_axis_tx_TREADY)
            $write("%c", dut.system_i.trv20_cdu_0_m_axis_tx_TDATA);

    always @(posedge clk100)
        if (rst100_n && dut.system_i.trv20_cpu_0.inst.st == 4'd3)
            $display("[CPU] EX pc=%h slot=%b ir=%h", dut.system_i.trv20_cpu_0.inst.pc, dut.system_i.trv20_cpu_0.inst.slot, dut.system_i.trv20_cpu_0.inst.ir);

    // Инъекция байтов команд напрямую в AXI4-Stream вход CDU для ускорения симуляции
    task send_byte(input [7:0] ch);
        begin
            @(posedge clk100);
            force dut.system_i.uart_cdu_bridge_0_m_axis_TDATA = ch;
            force dut.system_i.uart_cdu_bridge_0_m_axis_TVALID = 1'b1;
            @(posedge clk100);
            while (!dut.system_i.uart_cdu_bridge_0_m_axis_TREADY) @(posedge clk100);
            force dut.system_i.uart_cdu_bridge_0_m_axis_TVALID = 1'b0;
        end
    endtask

    task send_cmd(input [8*96-1:0] str, input integer wait_cyc);
        integer i;
        begin
            for (i = 95; i >= 0; i = i - 1) if (str[i*8 +: 8] != 8'h00) send_byte(str[i*8 +: 8]);
            repeat (wait_cyc) @(posedge clk100);
        end
    endtask

    initial begin
        force dut.system_i.uart_cdu_bridge_0_m_axis_TDATA = 8'h00;
        force dut.system_i.uart_cdu_bridge_0_m_axis_TVALID = 1'b0;
        force dut.system_i.trv20_cdu_0_m_axis_tx_TREADY = 1'b1;
        #200 sys_rst_n = 1'b1; wait (rst100_n === 1'b1); repeat (50) @(posedge clk100);

        // Загрузка машинного кода эталонного теста GTB-42, запуск и проверка результата в памяти (0x5C)
        $display("\n=== GTB 42 START ===");
        send_cmd("WM 0 ABBD89E9 BDAF797B F1797979 ABC47977 B4A97979 B63D797A AD3D7979 AD517992 AD6C7990 B3827979\n", 4000);
        send_cmd("WM 28 AD877991 B39E7979 A482D379 B6817979 AD677979 AD517992 B3667979 AB307979 BD0D797A B1B67979\n", 4000);
        send_cmd("WM 50 B34A797A ABC4797B C0067979 7979798D 7979798F 79797979\n", 3000);
        send_cmd("T\n", 500);
        send_cmd("R\n", 25000);
        send_cmd("I\n", 500);
        send_cmd("DR\n", 3000);
        send_cmd("DM 5C 3\n", 1500);
        $display("\n=== GTB 42 FINISHED ===");
        $finish;
    end
endmodule
