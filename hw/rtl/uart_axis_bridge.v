/**
 * @file uart_axis_bridge.v
 * @brief Аппаратный приёмопередатчик UART (8N1) с интерфейсом AXI4-Stream для отладчика CDU.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Мост между физическими линиями UART (RXD/TXD) и потоковым интерфейсом AXI4-Stream. */
module uart_axis_bridge #(
    parameter CLK_FREQ = 100000000, ///< Частота тактового сигнала clk в Гц
    parameter BAUD     = 115200     ///< Скорость обмена UART в бодах
)(
    input  wire       clk,           ///< Тактовый сигнал
    input  wire       rst_n,         ///< Асинхронный сброс активным низким уровнем
    input  wire       uart_rxd,      ///< Входная линия приёма данных UART
    output reg        uart_txd,      ///< Выходная линия передачи данных UART
    output reg  [7:0] m_axis_tdata,  ///< AXI4-Stream Master: принятый байт для CDU RX
    output reg        m_axis_tvalid, ///< AXI4-Stream Master: флаг валидности принятого байта
    input  wire       m_axis_tready, ///< AXI4-Stream Master: готовность CDU принять байт
    input  wire [7:0] s_axis_tdata,  ///< AXI4-Stream Slave: байт на передачу от CDU TX
    input  wire       s_axis_tvalid, ///< AXI4-Stream Slave: запрос на отправку байта
    output wire       s_axis_tready  ///< AXI4-Stream Slave: готовность передатчика к приёму нового байта
);
    localparam DIV = CLK_FREQ / BAUD;

    // Приёмник RX (UART -> AXIS) с трёхступенчатым синхронизатором и выборкой в середине бита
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

    // Передатчик TX (AXIS -> UART): старт-бит (0), 8 бит данных LSB-first, стоп-бит (1)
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
