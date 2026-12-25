/**
 * @file trv20_tbus_fabric.v
 * @brief Нативный арбитр (CPU/CDU) и декодер адресов шины T-Bus-20 перед AXI-мостом.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Арбитр-декодер T-Bus-20: S0 (CPU), S1 (CDU) -> M0 (Bridge), M1 (GPIO), M2 (UART). */
module trv20_tbus_fabric (
    input  wire        clk,          ///< Тактовый сигнал
    input  wire        rst_n,        ///< Асинхронный сброс активным низким уровнем
    input  wire [39:0] s0_out,       ///< Master 0 (CPU): адрес/данные
    output wire [39:0] s0_in,        ///< Master 0 (CPU): данные чтения
    output wire [3:0]  s0_err,       ///< Master 0 (CPU): код ошибки
    input  wire        s0_as,        ///< Master 0 (CPU): строб фазы адреса
    input  wire        s0_we,        ///< Master 0 (CPU): запись/чтение
    input  wire        s0_valid,     ///< Master 0 (CPU): запрос транзакции
    output wire        s0_ready,     ///< Master 0 (CPU): готовность
    input  wire [39:0] s1_out,       ///< Master 1 (CDU): адрес/данные
    output wire [39:0] s1_in,        ///< Master 1 (CDU): данные чтения
    output wire [3:0]  s1_err,       ///< Master 1 (CDU): код ошибки
    input  wire        s1_as,        ///< Master 1 (CDU): строб фазы адреса
    input  wire        s1_we,        ///< Master 1 (CDU): запись/чтение
    input  wire        s1_valid,     ///< Master 1 (CDU): запрос транзакции (приоритетный)
    output wire        s1_ready,     ///< Master 1 (CDU): готовность
    output wire [39:0] m0_out,       ///< Slave 0 (AXI Bridge): адрес/данные
    input  wire [39:0] m0_in,        ///< Slave 0 (AXI Bridge): данные чтения
    input  wire [3:0]  m0_err,       ///< Slave 0 (AXI Bridge): код ошибки
    output wire        m0_as,        ///< Slave 0 (AXI Bridge): строб фазы адреса
    output wire        m0_we,        ///< Slave 0 (AXI Bridge): запись/чтение
    output wire        m0_valid,     ///< Slave 0 (AXI Bridge): запрос транзакции
    input  wire        m0_ready,     ///< Slave 0 (AXI Bridge): готовность
    output wire [39:0] m1_out,       ///< Slave 1 (Native GPIO): адрес/данные
    input  wire [39:0] m1_in,        ///< Slave 1 (Native GPIO): данные чтения
    input  wire [3:0]  m1_err,       ///< Slave 1 (Native GPIO): код ошибки
    output wire        m1_as,        ///< Slave 1 (Native GPIO): строб фазы адреса
    output wire        m1_we,        ///< Slave 1 (Native GPIO): запись/чтение
    output wire        m1_valid,     ///< Slave 1 (Native GPIO): запрос транзакции
    input  wire        m1_ready,     ///< Slave 1 (Native GPIO): готовность
    output wire [39:0] m2_out,       ///< Slave 2 (Native UART): адрес/данные
    input  wire [39:0] m2_in,        ///< Slave 2 (Native UART): данные чтения
    input  wire [3:0]  m2_err,       ///< Slave 2 (Native UART): код ошибки
    output wire        m2_as,        ///< Slave 2 (Native UART): строб фазы адреса
    output wire        m2_we,        ///< Slave 2 (Native UART): запись/чтение
    output wire        m2_valid,     ///< Slave 2 (Native UART): запрос транзакции
    input  wire        m2_ready      ///< Slave 2 (Native UART): готовность
);

    reg       lock_m, owner_s1;
    reg [1:0] slv_lat;

    wire        sel_s1  = lock_m ? owner_s1 : s1_valid;
    wire [39:0] m_out   = sel_s1 ? s1_out   : s0_out;
    wire        m_as    = sel_s1 ? s1_as    : s0_as;
    wire        m_we    = sel_s1 ? s1_we    : s0_we;
    wire        m_valid = sel_s1 ? s1_valid : s0_valid;

    // Декодирование старших тритов: [19:18]=="++" (4'b1010), [7:4]==01 (GPIO) или 02 (UART)
    wire is_native = (m_out[39:36] == 4'b1010);
    wire [1:0] dec_slv = (is_native && (m_out[15:8] == 8'h01 || m_out[15:8] == 8'b0101_0110)) ? 2'd1 :
                         (is_native && (m_out[15:8] == 8'h02 || m_out[15:8] == 8'b0101_1000)) ? 2'd2 : 2'd0;
    wire [1:0] sel_slv = (m_valid && m_as) ? dec_slv : slv_lat;

    wire        m_ready = (sel_slv == 2'd1) ? m1_ready : ((sel_slv == 2'd2) ? m2_ready : m0_ready);
    wire [39:0] m_in    = (sel_slv == 2'd1) ? m1_in    : ((sel_slv == 2'd2) ? m2_in    : m0_in);
    wire [3:0]  m_err   = (sel_slv == 2'd1) ? m1_err   : ((sel_slv == 2'd2) ? m2_err   : m0_err);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lock_m <= 1'b0; owner_s1 <= 1'b0; slv_lat <= 2'd0;
        end else if (!m_valid) begin
            lock_m <= 1'b0;
        end else if (m_as && m_ready) begin
            lock_m <= 1'b1; owner_s1 <= sel_s1; slv_lat <= dec_slv;
        end else if (!m_as && m_ready) begin
            lock_m <= 1'b0;
        end
    end

    assign {m0_out, m0_as, m0_we} = {m_out, m_as, m_we};
    assign {m1_out, m1_as, m1_we} = {m_out, m_as, m_we};
    assign {m2_out, m2_as, m2_we} = {m_out, m_as, m_we};
    assign m0_valid = m_valid && (sel_slv == 2'd0);
    assign m1_valid = m_valid && (sel_slv == 2'd1);
    assign m2_valid = m_valid && (sel_slv == 2'd2);

    assign s0_in = m_in; assign s0_err = m_err; assign s0_ready = !sel_s1 && m_ready;
    assign s1_in = m_in; assign s1_err = m_err; assign s1_ready =  sel_s1 && m_ready;
endmodule
`default_nettype wire
