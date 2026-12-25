/**
 * @file tb_soc_uart.v
 * @brief Системный тестбенч полного SoC (system_wrapper) для проверки нативного trv20_uart через CDU.
 */
`timescale 1ns / 1ps

module tb_soc_uart;
    reg sys_clk_p = 0, sys_clk_n = 1, sys_rst_n = 0;
    always #2.5 begin sys_clk_p = ~sys_clk_p; sys_clk_n = ~sys_clk_n; end
    wire [4:0] led; wire uart_cdu_txd, uart_cpu_txd;

    system_wrapper dut (
        .led(led), .sys_clk_clk_n(sys_clk_n), .sys_clk_clk_p(sys_clk_p), .sys_rst_n(sys_rst_n),
        .uart_cdu_rxd(1'b1), .uart_cdu_txd(uart_cdu_txd), .uart_cpu_rxd(1'b1), .uart_cpu_txd(uart_cpu_txd)
    );

    wire clk100 = dut.system_i.clk_wiz_0_clk_out1;
    wire rst100_n = dut.system_i.rst_clk_wiz_0_100M_peripheral_aresetn;
    always @(posedge clk100)
        if (rst100_n && dut.system_i.trv20_cdu_0_m_axis_tx_TVALID && dut.system_i.trv20_cdu_0_m_axis_tx_TREADY)
            $write("%c", dut.system_i.trv20_cdu_0_m_axis_tx_TDATA);

    always @(posedge clk100) if (rst100_n) begin
        if (dut.system_i.trv20_uart_0.inst.tbus_valid || dut.system_i.trv20_uart_0.inst.tx_push_req || dut.system_i.trv20_uart_0.inst.tx_push || (dut.system_i.trv20_uart_0.inst.tx_axis_tvalid && dut.system_i.trv20_uart_0.inst.tx_axis_tready))
            $display("[T=%0t] v=%b as=%b we=%b rdy=%b out12=%h enc=%h req=%b push=%b txd_v=%b txd_r=%b txd=%h",
                $time, dut.system_i.trv20_uart_0.inst.tbus_valid, dut.system_i.trv20_uart_0.inst.tbus_as,
                dut.system_i.trv20_uart_0.inst.tbus_we, dut.system_i.trv20_uart_0.inst.tbus_ready,
                dut.system_i.trv20_uart_0.inst.tbus_out[11:0], dut.system_i.trv20_uart_0.inst.enc6_dout,
                dut.system_i.trv20_uart_0.inst.tx_push_req, dut.system_i.trv20_uart_0.inst.tx_push,
                dut.system_i.trv20_uart_0.inst.tx_axis_tvalid, dut.system_i.trv20_uart_0.inst.tx_axis_tready,
                dut.system_i.trv20_uart_0.inst.tx_axis_tdata);
    end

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

    task send_cmd(input [8*64-1:0] str, input integer wait_cyc);
        integer i;
        begin
            for (i = 63; i >= 0; i = i - 1) if (str[i*8 +: 8] != 8'h00) send_byte(str[i*8 +: 8]);
            repeat (wait_cyc) @(posedge clk100);
        end
    endtask

    initial begin
        force dut.system_i.uart_cdu_bridge_0_m_axis_TVALID = 1'b0;
        force dut.system_i.trv20_cdu_0_m_axis_tx_TREADY = 1'b1;
        #200 sys_rst_n = 1'b1; wait (rst100_n === 1'b1); repeat (50) @(posedge clk100);

        $display("\n=== NATIVE UART SOC TEST START ===");
        // 1. Зафорсим приём байта 'A' (0x41) в RX FIFO нативного UART и прочитаем tbus_rx (8000000201)
        @(posedge clk100);
        force dut.system_i.trv20_uart_0.inst.rx_axis_tdata  = 8'h41;
        force dut.system_i.trv20_uart_0.inst.rx_axis_tvalid = 1'b1;
        @(posedge clk100);
        release dut.system_i.trv20_uart_0.inst.rx_axis_tdata;
        release dut.system_i.trv20_uart_0.inst.rx_axis_tvalid;

        send_cmd("DM 8000000201 1\n", 1500);
        // 2. Запишем 'A' (0000000212) в tbus_tx (8000000200) и проверим байт на входе PHY TX
        send_cmd("WM 8000000200 0000000212\n", 1500);
        $display("\n[MON] tx_axis_tdata=0x%02h ('%c')", dut.system_i.trv20_uart_0.inst.tx_axis_tdata, dut.system_i.trv20_uart_0.inst.tx_axis_tdata);
        $display("=== NATIVE UART SOC TEST FINISHED ===");
        $finish;
    end
endmodule
`default_nettype wire
