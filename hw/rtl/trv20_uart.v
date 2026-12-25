/**
 * @file trv20_uart.v
 * @brief Нативный 6-тритный контроллер UART (8N1) с TX/RX FIFO на 8 байт для шины T-Bus-20.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Нативный контроллер UART T-Bus-20 с табличным кодеком 6 тритов <-> 8 бит. */
module trv20_uart #(
    parameter CLK_FREQ = 100000000, ///< Системная тактовая частота в Гц
    parameter BAUD     = 115200     ///< Скорость обмена UART в бодах
) (
    input  wire        clk,        ///< Тактовый сигнал
    input  wire        rst_n,      ///< Асинхронный сброс активным низким уровнем
    input  wire [39:0] tbus_out,   ///< T-Bus-20: входная шина адреса/данных от мастера
    output reg  [39:0] tbus_in,    ///< T-Bus-20: выходная шина прочитанных данных
    output reg  [3:0]  tbus_err,   ///< T-Bus-20: код ошибки шинной транзакции
    input  wire        tbus_as,    ///< T-Bus-20: строб фазы адреса (1 — адрес, 0 — данные)
    input  wire        tbus_we,    ///< T-Bus-20: направление обмена (1 — запись, 0 — чтение)
    input  wire        tbus_valid, ///< T-Bus-20: запрос транзакции
    output reg         tbus_ready, ///< T-Bus-20: подтверждение завершения фазы шины
    input  wire        uart_rxd,   ///< Входная последовательная линия приёма UART
    output wire        uart_txd,   ///< Выходная последовательная линия передачи UART
    output wire        irq         ///< Маскированный запрос на прерывание (по уровню)
);
    localparam [39:0] W20_ZERO = 40'h55_5555_5555;
    (* rom_style = "block" *) reg [7:0]  enc6_lut [0:4095];
    (* rom_style = "block" *) reg [11:0] dec6_lut [0:255];
    initial begin $readmemh("uart_enc6_lut.mem", enc6_lut); $readmemh("uart_dec6_lut.mem", dec6_lut); end
    reg [7:0] enc6_dout;
    always @(posedge clk) enc6_dout <= enc6_lut[tbus_out[11:0]];

    reg [7:0] tx_fifo [0:7];
    reg [7:0] rx_fifo [0:7];
    reg [2:0] tx_wr, tx_rd, rx_wr, rx_rd;
    reg [3:0] tx_cnt, rx_cnt;
    reg [1:0] tx_irq_en, rx_irq_en;
    reg [3:0] addr_lat;
    reg       phase_data, tx_push_req, tx_push, rx_pop, tx_pop_d;

    wire [7:0] rx_axis_tdata;
    wire       rx_axis_tvalid, tx_axis_tready;
    wire       rx_axis_tready = (rx_cnt < 4'd8);
    wire       tx_axis_tvalid = (tx_cnt != 4'd0);
    wire [7:0] tx_axis_tdata  = tx_fifo[tx_rd];
    wire       tx_pop         = tx_axis_tvalid && tx_axis_tready && !tx_pop_d;
    wire       rx_push        = rx_axis_tvalid && rx_axis_tready;

    uart_axis_bridge #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) u_phy (
        .clk(clk), .rst_n(rst_n), .uart_rxd(uart_rxd), .uart_txd(uart_txd),
        .m_axis_tdata(rx_axis_tdata), .m_axis_tvalid(rx_axis_tvalid), .m_axis_tready(rx_axis_tready),
        .s_axis_tdata(tx_axis_tdata), .s_axis_tvalid(tx_axis_tvalid), .s_axis_tready(tx_axis_tready)
    );

    wire [1:0] st_tx_busy = ((tx_cnt != 4'd0) || !tx_axis_tready) ? 2'b10 : 2'b01;
    wire [1:0] st_tx_emp  = (tx_cnt == 4'd0) ? 2'b10 : 2'b01;
    wire [1:0] st_rx_av   = (rx_cnt != 4'd0) ? 2'b10 : 2'b01;
    wire [1:0] st_rx_full = (rx_cnt == 4'd8) ? 2'b10 : 2'b01;
    assign irq = ((tx_irq_en == 2'b10) && (tx_cnt == 4'd0)) || ((rx_irq_en == 2'b10) && (rx_cnt != 4'd0));

    // Управление кольцевыми TX и RX FIFO глубиной 8 байт
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_wr <= 0; tx_rd <= 0; tx_cnt <= 0; tx_pop_d <= 0;
            rx_wr <= 0; rx_rd <= 0; rx_cnt <= 0;
        end else begin
            tx_pop_d <= tx_pop;
            if (tx_push) begin tx_fifo[tx_wr] <= enc6_dout; tx_wr <= tx_wr + 3'd1; end
            if (tx_pop)  tx_rd <= tx_rd + 3'd1;
            tx_cnt <= tx_cnt + {3'd0, tx_push} - {3'd0, tx_pop};

            if (rx_push) begin rx_fifo[rx_wr] <= rx_axis_tdata; rx_wr <= rx_wr + 3'd1; end
            if (rx_pop)  rx_rd <= rx_rd + 3'd1;
            rx_cnt <= rx_cnt + {3'd0, rx_push} - {3'd0, rx_pop};
        end
    end

    // Автомат шины T-Bus-20: +0 tbus_tx (W/O), +1 tbus_rx (R/O), +2 tbus_ctl (R/W)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tbus_in <= W20_ZERO; tbus_err <= 4'd0; tbus_ready <= 1'b0;
            tx_irq_en <= 2'b01; rx_irq_en <= 2'b01;
            addr_lat <= 4'd0; phase_data <= 1'b0; tx_push_req <= 1'b0; tx_push <= 1'b0; rx_pop <= 1'b0;
        end else begin
            tbus_ready <= 1'b0; tx_push <= tx_push_req; tx_push_req <= 1'b0; rx_pop <= 1'b0;
            if (!tbus_valid) phase_data <= 1'b0;
            else if (!phase_data && tbus_as) begin
                addr_lat <= tbus_out[3:0]; tbus_ready <= 1'b1; phase_data <= 1'b1;
            end else if (phase_data && !tbus_as) begin
                tbus_err <= 4'd0; tbus_ready <= 1'b1; phase_data <= 1'b0;
                if (tbus_we) begin
                    case (addr_lat)
                        4'h0, 4'b0101: if (tx_cnt < 4'd8) tx_push_req <= 1'b1;
                                 else tbus_err <= 4'd1;
                        4'h2, 4'b1000: begin tx_irq_en <= tbus_out[1:0]; rx_irq_en <= tbus_out[3:2]; end
                        default: tbus_err <= 4'd1;
                    endcase
                end else begin
                    case (addr_lat)
                        4'h1, 4'b0110: if (rx_cnt != 4'd0) begin
                                     rx_pop <= 1'b1;
                                     tbus_in <= {2'b10, 26'h155_5555, dec6_lut[rx_fifo[rx_rd]]};
                                 end else tbus_in <= {2'b01, 38'h15_5555_5555};
                        4'h2, 4'b1000: tbus_in <= {28'h555_5555, st_rx_full, st_rx_av, st_tx_emp, st_tx_busy, rx_irq_en, tx_irq_en};
                        default: begin tbus_in <= W20_ZERO; tbus_err <= 4'd1; end
                    endcase
                end
            end
        end
    end
endmodule
`default_nettype wire
