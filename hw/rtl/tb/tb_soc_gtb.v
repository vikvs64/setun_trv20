`timescale 1ns / 1ps

module tb_soc_gtb;
    reg sys_clk_p = 0, sys_clk_n = 1, sys_rst_n = 0;
    always #2.5 begin sys_clk_p = ~sys_clk_p; sys_clk_n = ~sys_clk_n; end

    wire [4:0] led;
    wire uart_cdu_txd, uart_cpu_txd;

    system_wrapper dut (
        .led(led), .sys_clk_clk_n(sys_clk_n), .sys_clk_clk_p(sys_clk_p), .sys_rst_n(sys_rst_n),
        .uart_cdu_rxd(1'b1), .uart_cdu_txd(uart_cdu_txd), .uart_cpu_rxd(1'b1), .uart_cpu_txd(uart_cpu_txd)
    );

    wire clk100   = dut.system_i.clk_wiz_0_clk_out1;
    wire rst100_n = dut.system_i.rst_clk_wiz_0_100M_peripheral_aresetn;

    always @(posedge clk100)
        if (rst100_n && dut.system_i.trv20_cdu_0_m_axis_tx_TVALID && dut.system_i.trv20_cdu_0_m_axis_tx_TREADY)
            $write("%c", dut.system_i.trv20_cdu_0_m_axis_tx_TDATA);

    task send_byte(input [7:0] ch);
        begin
            @(posedge clk100);
            force dut.system_i.uart_cdu_bridge_0_m_axis_TDATA  = ch;
            force dut.system_i.uart_cdu_bridge_0_m_axis_TVALID = 1'b1;
            @(posedge clk100);
            while (!dut.system_i.uart_cdu_bridge_0_m_axis_TREADY) @(posedge clk100);
            force dut.system_i.uart_cdu_bridge_0_m_axis_TVALID = 1'b0;
        end
    endtask

    task send_cmd(input [8*64-1:0] str);
        integer i;
        begin
            for (i = 63; i >= 0; i = i - 1)
                if (str[i*8 +: 8] != 8'h00) send_byte(str[i*8 +: 8]);
            repeat (2500) @(posedge clk100);
        end
    endtask

    initial begin
        force dut.system_i.uart_cdu_bridge_0_m_axis_TDATA  = 8'h00;
        force dut.system_i.uart_cdu_bridge_0_m_axis_TVALID = 1'b0;
        force dut.system_i.trv20_cdu_0_m_axis_tx_TREADY    = 1'b1;
        #200 sys_rst_n = 1'b1;
        wait (rst100_n === 1'b1);
        repeat (50) @(posedge clk100);

        $display("\n=== GTB START ===");
        send_cmd("WM 0 7979797A 79797978 01020304\n");
        send_cmd("DM 0 3\n");
        send_cmd("WM 3C4 00000000 79797979 F2F2F2F2\n");
        send_cmd("DM 3C4 3\n");
        $display("\n=== GTB FINISHED ===");
        $finish;
    end
endmodule
