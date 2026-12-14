`timescale 1ns / 1ps
`default_nettype none

module uart_axis_bridge #(
    parameter CLK_FREQ = 100000000,
    parameter BAUD     = 115200
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       uart_rxd,
    output reg        uart_txd,
    // AXI4-Stream Master -> CDU RX
    output reg  [7:0] m_axis_tdata,
    output reg        m_axis_tvalid,
    input  wire       m_axis_tready,
    // AXI4-Stream Slave <- CDU TX
    input  wire [7:0] s_axis_tdata,
    input  wire       s_axis_tvalid,
    output wire       s_axis_tready
);
    localparam DIV = CLK_FREQ / BAUD;

    // --- RX (UART -> AXIS) ---
    reg [15:0] rx_cnt = 0;
    reg [3:0]  rx_bit = 0;
    reg [7:0]  rx_sh  = 0;
    reg [2:0]  rx_sync = 3'b111;
    always @(posedge clk) rx_sync <= {rx_sync[1:0], uart_rxd};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_bit <= 0; rx_cnt <= 0; m_axis_tvalid <= 0; m_axis_tdata <= 0;
        end else begin
            if (m_axis_tvalid && m_axis_tready) m_axis_tvalid <= 0;
            if (rx_bit == 0) begin
                if (!rx_sync[2]) begin rx_bit <= 1; rx_cnt <= DIV >> 1; end
            end else if (rx_cnt != 0) begin
                rx_cnt <= rx_cnt - 1;
            end else begin
                rx_cnt <= DIV - 1;
                if (rx_bit >= 2 && rx_bit <= 9) rx_sh[rx_bit - 2] <= rx_sync[2];
                if (rx_bit == 10) begin
                    rx_bit <= 0;
                    if (rx_sync[2]) begin m_axis_tdata <= rx_sh; m_axis_tvalid <= 1; end
                end else rx_bit <= rx_bit + 1;
            end
        end
    end

    // --- TX (AXIS -> UART) ---
    reg [15:0] tx_cnt = 0;
    reg [3:0]  tx_bit = 0;
    reg [9:0]  tx_sh  = 10'h3FF;
    assign s_axis_tready = (tx_bit == 0);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_bit <= 0; tx_cnt <= 0; uart_txd <= 1'b1;
        end else if (tx_bit == 0) begin
            uart_txd <= 1'b1;
            if (s_axis_tvalid) begin
                tx_sh <= {1'b1, s_axis_tdata, 1'b0};
                tx_bit <= 1; tx_cnt <= DIV - 1;
            end
        end else if (tx_cnt != 0) begin
            tx_cnt <= tx_cnt - 1;
        end else begin
            uart_txd <= tx_sh[0];
            tx_sh <= {1'b1, tx_sh[9:1]};
            tx_cnt <= DIV - 1;
            tx_bit <= (tx_bit == 10) ? 0 : (tx_bit + 1);
        end
    end
endmodule
`default_nettype wire

