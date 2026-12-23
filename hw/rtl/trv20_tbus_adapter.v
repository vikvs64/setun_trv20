/**
 * @file trv20_tbus_adapter.v
 * @brief Двухпортовый арбитр и мост между троичной шиной T-Bus-20 (CPU/CDU) и AXI4-Lite.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Адаптер-мост T-Bus-20 <-> AXI4-Lite с приоритетом CDU и сторожевым таймером транзакции. */
module trv20_tbus_adapter (
    input  wire        clk,            ///< Тактовый сигнал
    input  wire        rst_n,          ///< Асинхронный сброс активным низким уровнем
    input  wire [39:0] tbus_out,       ///< Выходная шина адреса/данных от CPU
    output reg  [39:0] tbus_in,        ///< Входная шина данных чтения для CPU
    output reg  [3:0]  tbus_err,       ///< Код ошибки транзакции для CPU
    input  wire        tbus_as,        ///< Строб фазы адреса от CPU (1 — адрес, 0 — данные)
    input  wire        tbus_we,        ///< Направление обмена CPU (1 — запись, 0 — чтение)
    input  wire        tbus_valid,     ///< Запрос транзакции от CPU
    output reg         tbus_ready,     ///< Подтверждение завершения фазы для CPU
    input  wire [39:0] cdu_tbus_out,   ///< Выходная шина адреса/данных от отладчика CDU
    output reg  [39:0] cdu_tbus_in,    ///< Входная шина данных чтения для CDU
    output reg  [3:0]  cdu_tbus_err,   ///< Код ошибки транзакции для CDU
    input  wire        cdu_tbus_as,    ///< Строб фазы адреса от CDU
    input  wire        cdu_tbus_we,    ///< Направление обмена CDU
    input  wire        cdu_tbus_valid, ///< Запрос транзакции от CDU (приоритетный)
    output reg         cdu_tbus_ready, ///< Подтверждение завершения фазы для CDU
    output reg  [31:0] m_axi_awaddr,   ///< AXI4-Lite: адрес записи
    output wire [2:0]  m_axi_awprot,   ///< AXI4-Lite: атрибуты защиты записи
    output reg         m_axi_awvalid,  ///< AXI4-Lite: валидность адреса записи
    input  wire        m_axi_awready,  ///< AXI4-Lite: готовность приёмника адреса записи
    output reg  [31:0] m_axi_wdata,    ///< AXI4-Lite: данные записи (упакованные 4 трайта)
    output wire [3:0]  m_axi_wstrb,    ///< AXI4-Lite: маска байтов записи
    output reg         m_axi_wvalid,   ///< AXI4-Lite: валидность данных записи
    input  wire        m_axi_wready,   ///< AXI4-Lite: готовность приёмника данных записи
    input  wire [1:0]  m_axi_bresp,    ///< AXI4-Lite: статус ответа на запись
    input  wire        m_axi_bvalid,   ///< AXI4-Lite: валидность ответа на запись
    output reg         m_axi_bready,   ///< AXI4-Lite: готовность принять ответ на запись
    output reg  [31:0] m_axi_araddr,   ///< AXI4-Lite: адрес чтения
    output wire [2:0]  m_axi_arprot,   ///< AXI4-Lite: атрибуты защиты чтения
    output reg         m_axi_arvalid,  ///< AXI4-Lite: валидность адреса чтения
    input  wire        m_axi_arready,  ///< AXI4-Lite: готовность приёмника адреса чтения
    input  wire [31:0] m_axi_rdata,    ///< AXI4-Lite: прочитанные 32-битные данные
    input  wire [1:0]  m_axi_rresp,    ///< AXI4-Lite: статус ответа на чтение
    input  wire        m_axi_rvalid,   ///< AXI4-Lite: валидность прочитанных данных
    output reg         m_axi_rready    ///< AXI4-Lite: готовность принять прочитанные данные
);
    assign m_axi_awprot = 3'b000;
    assign m_axi_arprot = 3'b000;
    assign m_axi_wstrb  = 4'hF;

    reg        owner_cdu;
    reg  [2:0] st;
    reg  [9:0] wdog;
    wire        sel_cdu   = (st == 3'd0) ? cdu_tbus_valid : owner_cdu;
    wire [39:0] mux_out   = sel_cdu ? cdu_tbus_out   : tbus_out;
    wire        mux_as    = sel_cdu ? cdu_tbus_as    : tbus_as;
    wire        mux_we    = sel_cdu ? cdu_tbus_we    : tbus_we;
    wire        mux_valid = sel_cdu ? cdu_tbus_valid : tbus_valid;

    wire [31:0] packed_w32;
    wire [39:0] sdata_w20;
    trv20_tryte_pack   u_pk (.w20(mux_out), .u32(packed_w32));
    trv20_tryte_unpack u_up (.u32(m_axi_rdata), .w20(sdata_w20));

    // Конечный автомат моста: wdog запускается в начале транзакции (st=0) и останавливается при завершении (st->0)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= 0; owner_cdu <= 0; wdog <= 0; tbus_ready <= 0; cdu_tbus_ready <= 0;
            tbus_in <= 40'h55_5555_5555; cdu_tbus_in <= 40'h55_5555_5555; tbus_err <= 0; cdu_tbus_err <= 0;
            m_axi_awaddr <= 0; m_axi_wdata <= 0; m_axi_araddr <= 0;
            m_axi_awvalid <= 0; m_axi_wvalid <= 0; m_axi_bready <= 0; m_axi_arvalid <= 0; m_axi_rready <= 0;
        end else begin
            tbus_ready <= 0; cdu_tbus_ready <= 0;
            if (st != 3'd0 && wdog != 10'd0) wdog <= wdog - 10'd1;
            case (st)
                3'd0: if (mux_valid && mux_as) begin
                    owner_cdu <= cdu_tbus_valid; wdog <= 10'd1023;
                    m_axi_awaddr <= {packed_w32[29:0], 2'b00}; m_axi_araddr <= {packed_w32[29:0], 2'b00};
                    if (cdu_tbus_valid) cdu_tbus_ready <= 1; else tbus_ready <= 1;
                    st <= 3'd1;
                end
                3'd1: if (!mux_valid || wdog == 10'd0) begin
                    wdog <= 10'd0; st <= 3'd0;
                end else if (!mux_as) begin
                    if (mux_we) begin m_axi_awvalid <= 1; m_axi_wdata <= packed_w32; m_axi_wvalid <= 1; m_axi_bready <= 1; st <= 3'd2; end
                    else        begin m_axi_arvalid <= 1; m_axi_rready <= 1; st <= 3'd3; end
                end
                3'd2: begin
                    if (m_axi_awvalid && m_axi_awready) m_axi_awvalid <= 0;
                    if (m_axi_wvalid  && m_axi_wready)  m_axi_wvalid  <= 0;
                    if (m_axi_bvalid || wdog == 10'd0) begin
                        m_axi_awvalid <= 0; m_axi_wvalid <= 0; m_axi_bready <= 0; wdog <= 10'd0;
                        if (owner_cdu) begin cdu_tbus_err <= (wdog == 0) ? 4'd3 : ((m_axi_bresp != 0) ? 4'd2 : 4'd0); cdu_tbus_ready <= 1; end
                        else           begin tbus_err     <= (wdog == 0) ? 4'd3 : ((m_axi_bresp != 0) ? 4'd2 : 4'd0); tbus_ready     <= 1; end
                        st <= 3'd0;
                    end
                end
                3'd3: begin
                    if (m_axi_arvalid && m_axi_arready) m_axi_arvalid <= 0;
                    if (m_axi_rvalid || wdog == 10'd0) begin
                        m_axi_arvalid <= 0; m_axi_rready <= 0; wdog <= 10'd0;
                        if (owner_cdu) begin cdu_tbus_in <= sdata_w20; cdu_tbus_err <= (wdog == 0) ? 4'd3 : ((m_axi_rresp != 0) ? 4'd2 : 4'd0); cdu_tbus_ready <= 1; end
                        else           begin tbus_in     <= sdata_w20; tbus_err     <= (wdog == 0) ? 4'd3 : ((m_axi_rresp != 0) ? 4'd2 : 4'd0); tbus_ready     <= 1; end
                        st <= 3'd0;
                    end
                end
            endcase
        end
    end
endmodule
`default_nettype wire
