/**
 * @file trv20_gpio.v
 * @brief Нативный 20-тритный контроллер GPIO для шины T-Bus-20.
 * @details Реализует регистры OUT (R/W, +0), IN (R/O, +1) и MASK (R/W, +2)
 *          с генерацией уровневого прерывания irq при изменении разрешённых тритов.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Нативный 20-тритный контроллер ввода-вывода T-Bus-20. */
module trv20_gpio (
    input  wire        clk,        ///< Системный тактовый сигнал
    input  wire        rst_n,      ///< Асинхронный сброс активным низким уровнем
    input  wire [39:0] tbus_out,   ///< T-Bus-20: входная шина адреса/данных от мастера
    output reg  [39:0] tbus_in,    ///< T-Bus-20: выходная шина прочитанных данных
    output reg  [3:0]  tbus_err,   ///< T-Bus-20: код ошибки шинной транзакции
    input  wire        tbus_as,    ///< T-Bus-20: строб фазы адреса (1 — адрес, 0 — данные)
    input  wire        tbus_we,    ///< T-Bus-20: направление обмена (1 — запись, 0 — чтение)
    input  wire        tbus_valid, ///< T-Bus-20: запрос транзакции
    output reg         tbus_ready, ///< T-Bus-20: подтверждение завершения фазы шины
    output reg  [39:0] gpio_out,   ///< Выходная 20-тритная шина (2 бита на трит)
    input  wire [39:0] gpio_in,    ///< Входная 20-тритная шина (от внешнего антидребезга)
    output reg         irq         ///< Уровневый запрос прерывания (1 — активен)
);
    localparam [39:0] W20_ZERO = 40'h55_5555_5555; // Симметричный троичный ноль

    reg [39:0] mask_reg;
    reg [39:0] prev_in;
    reg [3:0]  addr_lat;
    reg        phase_data;

    // Детектор изменения любого из 20 входных тритов при активной маске ('+' == 2'b10)
    wire [19:0] trit_irq_vec;
    genvar gi;
    generate
        for (gi = 0; gi < 20; gi = gi + 1) begin : gen_trit_irq
            wire [1:0] cur_t  = gpio_in[2*gi+1 : 2*gi];
            wire [1:0] prv_t  = prev_in[2*gi+1 : 2*gi];
            wire [1:0] msk_t  = mask_reg[2*gi+1 : 2*gi];
            assign trit_irq_vec[gi] = (cur_t != prv_t) && (msk_t == 2'b10);
        end
    endgenerate
    wire any_trit_irq = |trit_irq_vec;

    // Конечный автомат шины T-Bus-20 и управление защёлкой прерывания irq
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tbus_in <= W20_ZERO; tbus_err <= 4'd0; tbus_ready <= 1'b0;
            gpio_out <= W20_ZERO; mask_reg <= W20_ZERO; prev_in <= W20_ZERO;
            addr_lat <= 4'd0; phase_data <= 1'b0; irq <= 1'b0;
        end else begin
            tbus_ready <= 1'b0;
            prev_in    <= gpio_in;
            if (any_trit_irq) irq <= 1'b1;

            if (!tbus_valid) begin
                phase_data <= 1'b0;
            end else if (!phase_data && tbus_as) begin
                addr_lat   <= tbus_out[3:0];
                tbus_ready <= 1'b1;
                phase_data <= 1'b1;
            end else if (phase_data && !tbus_as) begin
                tbus_err   <= 4'd0;
                tbus_ready <= 1'b1;
                phase_data <= 1'b0;
                if (tbus_we) begin
                    case (addr_lat)
                        4'h0, 4'b0101: gpio_out <= tbus_out; // Смещение +0 (00): OUT (R/W)
                        4'h2, 4'b1000: mask_reg <= tbus_out; // Смещение +2 (02): MASK (R/W)
                        default: tbus_err <= 4'd1;     // Ошибка: IN (R/O) или неверный адрес
                    endcase
                end else begin
                    case (addr_lat)
                        4'h0, 4'b0101: tbus_in <= gpio_out;  // Смещение +0 (00): чтение OUT
                        4'h1, 4'b0110: begin                 // Смещение +1 (01): чтение IN и сброс irq
                            tbus_in <= gpio_in;
                            if (!any_trit_irq) irq <= 1'b0;
                        end
                        4'h2, 4'b1000: tbus_in <= mask_reg;  // Смещение +2 (02): чтение MASK
                        default: begin
                            tbus_in  <= W20_ZERO;
                            tbus_err <= 4'd1;
                        end
                    endcase
                end
            end
        end
    end
endmodule
`default_nettype wire
