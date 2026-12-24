/**
 * @file tb_soc_gtb.v
 * @brief Системный тестбенч полного Vivado Block Design (system_wrapper) с тестом GTB-42 (девятеричный CLI).
 */
`timescale 1ns / 1ps

/** @brief Верификационное окружение верхней обёртки SoC для прогона теста GTB-42 через CDU. */
module tb_soc_gtb;
    reg sys_clk_p = 0, sys_clk_n = 1, sys_rst_n = 0;
    always #2.5 begin sys_clk_p = ~sys_clk_p; sys_clk_n = ~sys_clk_n; end

    wire [4:0] led;
    wire uart_cdu_txd, uart_cpu_txd;

    system_wrapper dut (
        .led(led), .sys_clk_clk_n(sys_clk_n), .sys_clk_clk_p(sys_clk_p), .sys_rst_n(sys_rst_n),
        .uart_cdu_rxd(1'b1), .uart_cdu_txd(uart_cdu_txd), .uart_cpu_rxd(1'b1), .uart_cpu_txd(uart_cpu_txd)
    );

    wire clk100 = dut.system_i.clk_wiz_0_clk_out1;
    wire rst100_n = dut.system_i.rst_clk_wiz_0_100M_peripheral_aresetn;
    always @(posedge clk100)
        if (rst100_n && dut.system_i.trv20_cdu_0_m_axis_tx_TVALID && dut.system_i.trv20_cdu_0_m_axis_tx_TREADY)
            $write("%c", dut.system_i.trv20_cdu_0_m_axis_tx_TDATA);

    always @(posedge clk100)
        if (rst100_n && dut.system_i.trv20_cpu_0.inst.st == 4'd3)
            $display("[CPU] EX pc=%h slot=%b ir=%h", dut.system_i.trv20_cpu_0.inst.pc, dut.system_i.trv20_cpu_0.inst.slot, dut.system_i.trv20_cpu_0.inst.ir);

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

    task send_cmd(input [8*128-1:0] str, input integer wait_cyc);
        integer i;
        begin
            for (i = 127; i >= 0; i = i - 1) if (str[i*8 +: 8] != 8'h00) send_byte(str[i*8 +: 8]);
            repeat (wait_cyc) @(posedge clk100);
        end
    endtask

    initial begin
        force dut.system_i.uart_cdu_bridge_0_m_axis_TDATA = 8'h00;
        force dut.system_i.uart_cdu_bridge_0_m_axis_TVALID = 1'b0;
        force dut.system_i.trv20_cdu_0_m_axis_tx_TREADY = 1'b1;
        #200 sys_rst_n = 1'b1; wait (rst100_n === 1'b1); repeat (50) @(posedge clk100);

        $display("\n=== GTB 42 START (NONARY CLI) ===");
        send_cmd({"WM 0 ", u32_to_nonary(32'hABBD89E9), " ", u32_to_nonary(32'hBDAF797B), " ", u32_to_nonary(32'hF1797979), " ", u32_to_nonary(32'hABC47977), " ", u32_to_nonary(32'hB4A97979), " ", u32_to_nonary(32'hB63D797A), " ", u32_to_nonary(32'hAD3D7979), " ", u32_to_nonary(32'hAD517992), " ", u32_to_nonary(32'hAD6C7990), " ", u32_to_nonary(32'hB3827979), "\n"}, 6000);
        send_cmd({"WM 11 ", u32_to_nonary(32'hAD877991), " ", u32_to_nonary(32'hB39E7979), " ", u32_to_nonary(32'hA482D379), " ", u32_to_nonary(32'hB6817979), " ", u32_to_nonary(32'hAD677979), " ", u32_to_nonary(32'hAD517992), " ", u32_to_nonary(32'hB3667979), " ", u32_to_nonary(32'hAB307979), " ", u32_to_nonary(32'hBD0D797A), " ", u32_to_nonary(32'hB1B67979), "\n"}, 6000);
        send_cmd({"WM 22 ", u32_to_nonary(32'hB34A797A), " ", u32_to_nonary(32'hABC4797B), " ", u32_to_nonary(32'hC0067979), " ", u32_to_nonary(32'h7979798D), " ", u32_to_nonary(32'h7979798F), " ", u32_to_nonary(32'h79797979), "\n"}, 4000);
        send_cmd("T\n", 500);
        send_cmd("R\n", 25000);
        send_cmd("I\n", 500);
        send_cmd("DR\n", 4000);
        send_cmd("DM 25 3\n", 2000);
        $display("\n=== GTB 42 FINISHED ===");
        $finish;
    end
endmodule
