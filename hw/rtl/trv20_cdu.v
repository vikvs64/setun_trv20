/**
 * @file trv20_cdu.v
 * @brief Центральный блок отладки и управления (CDU) с девятеричным CLI-монитором UART.
 */
`timescale 1ns / 1ps
`default_nettype none

/** @brief Отладчик CDU: интерактивный CLI (TRV2>) в девятеричной записи (0..8), доступ к T-Bus-20 и CPU. */
module trv20_cdu #(
    parameter [31:0] CPU_VER     = 32'h0001_0000, ///< Версия аппаратного ядра CPU
    parameter [31:0] ISA_CAPS    = 32'h0000_0007, ///< Битовая маска поддерживаемых расширений ISA
    parameter [31:0] MEM_BRAM_KB = 32'd64,        ///< Объём встроенной блочной памяти в КБ
    parameter [31:0] SYS_CLK_MHZ = 32'd100        ///< Системная тактовая частота в МГц
) (
    input  wire        clk,              ///< Системный тактовый сигнал
    input  wire        rst_sys_n,        ///< Внешний системный сброс активным низким уровнем
    output wire        rst_cpu_n,        ///< Сброс ядра CPU (системный + программный)
    output wire        heartbeat_led,    ///< Индикатор активности (мигает быстрее при работе CPU)
    input  wire [7:0]  s_axis_rx_tdata,  ///< AXI4-Stream RX: принятый символ команды от UART
    input  wire        s_axis_rx_tvalid, ///< AXI4-Stream RX: валидность символа команды
    output wire        s_axis_rx_tready, ///< AXI4-Stream RX: готовность CDU принять символ
    output reg  [7:0]  m_axis_tx_tdata,  ///< AXI4-Stream TX: символ ответа в консоль UART
    output reg         m_axis_tx_tvalid, ///< AXI4-Stream TX: валидность символа ответа
    input  wire        m_axis_tx_tready, ///< AXI4-Stream TX: готовность передатчика UART
    output reg  [39:0] cdu_tbus_out,     ///< T-Bus-20: выходная шина адреса/данных от CDU
    input  wire [39:0] cdu_tbus_in,      ///< T-Bus-20: входная шина данных чтения для CDU
    input  wire [3:0]  cdu_tbus_err,     ///< T-Bus-20: код ошибки шинной транзакции
    output reg         cdu_tbus_as,      ///< T-Bus-20: строб фазы адреса (1 — адрес, 0 — данные)
    output reg         cdu_tbus_we,      ///< T-Bus-20: направление обмена (1 — запись, 0 — чтение)
    output reg         cdu_tbus_valid,   ///< T-Bus-20: запрос транзакции на шину
    input  wire        cdu_tbus_ready,   ///< T-Bus-20: подтверждение завершения фазы шины
    output reg  [6:0]  m_cpu_awaddr,     ///< AXI4-Lite Debug: адрес записи регистра управления CPU
    output reg         m_cpu_awvalid,    ///< AXI4-Lite Debug: валидность адреса записи
    input  wire        m_cpu_awready,    ///< AXI4-Lite Debug: готовность CPU принять адрес записи
    output reg  [31:0] m_cpu_wdata,      ///< AXI4-Lite Debug: данные записи в регистр CPU
    output wire [3:0]  m_cpu_wstrb,      ///< AXI4-Lite Debug: маска байтов записи
    output reg         m_cpu_wvalid,     ///< AXI4-Lite Debug: валидность данных записи
    input  wire        m_cpu_wready,     ///< AXI4-Lite Debug: готовность CPU принять данные записи
    input  wire [1:0]  m_cpu_bresp,      ///< AXI4-Lite Debug: статус ответа на запись
    input  wire        m_cpu_bvalid,     ///< AXI4-Lite Debug: валидность ответа на запись
    output reg         m_cpu_bready,     ///< AXI4-Lite Debug: готовность CDU принять ответ
    output reg  [6:0]  m_cpu_araddr,     ///< AXI4-Lite Debug: адрес чтения отладочного регистра CPU
    output reg         m_cpu_arvalid,    ///< AXI4-Lite Debug: валидность адреса чтения
    input  wire        m_cpu_arready,    ///< AXI4-Lite Debug: готовность CPU принять адрес чтения
    input  wire [31:0] m_cpu_rdata,      ///< AXI4-Lite Debug: прочитанное значение регистра CPU
    input  wire [1:0]  m_cpu_rresp,      ///< AXI4-Lite Debug: статус ответа на чтение
    input  wire        m_cpu_rvalid,     ///< AXI4-Lite Debug: валидность прочитанных данных
    output reg         m_cpu_rready      ///< AXI4-Lite Debug: готовность CDU принять данные чтения
);
    assign m_cpu_wstrb = 4'hF;

    // Управление сбросом ядра CPU и индикатором активности heartbeat_led
    reg [26:0] hb_cnt;
    reg cpu_running, cpu_soft_rst_n;
    assign rst_cpu_n = rst_sys_n & cpu_soft_rst_n;
    always @(posedge clk or negedge rst_sys_n) if (!rst_sys_n) hb_cnt <= 0; else hb_cnt <= hb_cnt + 27'd1;
    assign heartbeat_led = cpu_running ? hb_cnt[23] : hb_cnt[25];

    // Вспомогательные функции разбора и форматирования девятеричных цифр (0..8 = 2 трита)
    function [7:0] to_up(input [7:0] c); to_up = (c >= "a" && c <= "z") ? (c - 8'd32) : c; endfunction
    function is_non(input [7:0] c); is_non = (c >= "0" && c <= "8"); endfunction
    function [3:0] nval(input [7:0] c);
        reg [3:0] d, rem;
        begin
            d = c[3:0];
            if (d >= 4'd6) begin rem = d - 4'd6; nval = {2'b10, rem[1:0]}; end
            else if (d >= 4'd3) begin rem = d - 4'd3; nval = {2'b01, rem[1:0]}; end
            else nval = {2'b00, d[1:0]};
        end
    endfunction
    function [7:0] nchr(input [3:0] t2); nchr = 8'd48 + {4'd0, (t2[3:2] * 4'd3) + {2'b00, t2[1:0]}}; endfunction

    reg [31:0] cpu_pc, cpu_rrdata, pending_reg_wdata, cmd_tok;
    reg [39:0] acc_w20, cmd_taddr, cmd_twdata;
    reg [7:0]  cpu_status, cmd_raw_idx, cnt_val, pending_cmd_val, pending_reg_idx, reg_idx, tx_buf [0:47];
    reg [5:0]  tx_len, tx_pos;
    reg [3:0]  st, poll_st;
    reg [9:0]  wdog;
    reg        pending_cpu_cmd, cmd_ack_clr, has_num, in_prompt, add_start, tbus_phase;

    wire [39:0] add_sum_w20, cpu_pc_w20, cpu_rrdata_w20;
    wire [31:0] acc_u32;
    wire [1:0]  add_cout, add_om;
    wire        add_busy, add_done;

    // Преобразование между 40-битным словом CLI (10 цифр 0..8) и 32-битным форматом отладочного порта CPU
    trv20_tryte_pack   u_cli_pack_w (.w20(acc_w20), .u32(acc_u32));
    trv20_tryte_unpack u_cli_unpk_p (.u32(cpu_pc), .w20(cpu_pc_w20));
    trv20_tryte_unpack u_cli_unpk_r (.u32(cpu_rrdata), .w20(cpu_rrdata_w20));

    // Последовательный троичный сумматор для точного инкремента 20-тритного адреса слова (+1)
    trv20_univ_adder #(.WIDTH(20), .CHUNK(1)) u_addr_inc (
        .clk(clk), .rst_n(rst_sys_n), .start(add_start),
        .a(cmd_taddr), .b(40'h00_0000_0001),
        .a_uns(1'b1), .b_uns(1'b1), .res_uns(1'b1), .sub(1'b0),
        .sum(add_sum_w20), .cout(add_cout), .omega(add_om), .busy(add_busy), .done(add_done)
    );
    localparam [3:0] ST_CMD=0, ST_A1=1, ST_A2=2, ST_WM=3, ST_MRD=4, ST_MWT=5, ST_MWB=6, ST_RST=7, ST_RRD=8, ST_TX=9, ST_PR=10, ST_HLP=11;
    localparam [0:48*8-1] HLP_STR = {"I:inf P:pau R:run S:stp T:rst DR DM WR WM", 8'h0A, 8'h0D};
    assign s_axis_rx_tready = (!m_axis_tx_tvalid) && (st <= ST_WM);
    wire [7:0] rx_up = to_up(s_axis_rx_tdata);
    wire rx_eol = (s_axis_rx_tdata == 8'h0A) || (s_axis_rx_tdata == 8'h0D);
    wire rx_sp  = (s_axis_rx_tdata == 8'h20) || (s_axis_rx_tdata == 8'h09);
    wire [7:0] acc_non_u8 = (acc_w20[7:6]*8'd27) + (acc_w20[5:4]*8'd9) + (acc_w20[3:2]*8'd3) + {6'd0, acc_w20[1:0]};

    task put_w20(input [5:0] p, input [39:0] w);
        begin
            tx_buf[p+0]=nchr(w[39:36]); tx_buf[p+1]=nchr(w[35:32]); tx_buf[p+2]=nchr(w[31:28]); tx_buf[p+3]=nchr(w[27:24]); tx_buf[p+4]=nchr(w[23:20]);
            tx_buf[p+5]=nchr(w[19:16]); tx_buf[p+6]=nchr(w[15:12]); tx_buf[p+7]=nchr(w[11:8]);  tx_buf[p+8]=nchr(w[7:4]);   tx_buf[p+9]=nchr(w[3:0]);
        end
    endtask

    // Основной конечный автомат интерактивного CLI-монитора (команды I/P/R/S/T/DR/DM/WR/WM)
    always @(posedge clk or negedge rst_sys_n) begin
        if (!rst_sys_n) begin
            st<=ST_PR; m_axis_tx_tdata<=0; m_axis_tx_tvalid<=0; cpu_soft_rst_n<=1; cpu_running<=0; pending_cpu_cmd<=0;
            pending_cmd_val<=0; pending_reg_idx<=0; pending_reg_wdata<=0; reg_idx<=0; cnt_val<=0; cmd_raw_idx<=0;
            cdu_tbus_valid<=0; cdu_tbus_as<=0; cdu_tbus_we<=0; cdu_tbus_out<=40'h55_5555_5555; add_start<=0; tbus_phase<=0;
            cmd_tok<=0; acc_w20<=0; has_num<=0; tx_len<=0; tx_pos<=0; wdog<=0; in_prompt<=0; cmd_taddr<=0; cmd_twdata<=0;
        end else begin
            add_start <= 0;
            if (cmd_ack_clr) pending_cpu_cmd <= 0;
            if (m_axis_tx_tvalid && m_axis_tx_tready) m_axis_tx_tvalid <= 0;
            if (!m_axis_tx_tvalid) case (st)
                ST_CMD: if (s_axis_rx_tvalid) begin
                    if (!rx_eol && s_axis_rx_tdata >= 8'h20) begin m_axis_tx_tdata <= s_axis_rx_tdata; m_axis_tx_tvalid <= 1; end
                    if (rx_eol) begin if (cmd_tok=="DR") begin reg_idx<=0; pending_cpu_cmd<=1; pending_cmd_val<=8'd5; pending_reg_idx<=0; wdog<=10'd1023; tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_len<=2; tx_pos<=0; st<=ST_TX; end else begin cmd_tok<=0; st<=ST_PR; end end
                    else if (cmd_tok==0 && rx_up=="I") begin tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="I"; tx_buf[3]<="N"; tx_buf[4]<="F"; tx_buf[5]<="O"; tx_buf[6]<=" "; tx_buf[7]<="p"; tx_buf[8]<="c"; tx_buf[9]<="="; put_w20(10, cpu_pc_w20); tx_buf[20]<=" "; tx_buf[21]<="s"; tx_buf[22]<="t"; tx_buf[23]<="="; tx_buf[24]<=nchr({2'b00, cpu_status[7:6]}); tx_buf[25]<=nchr(cpu_status[3:0]); tx_buf[26]<=8'h0A; tx_buf[27]<=8'h0D; tx_len<=28; tx_pos<=0; st<=ST_TX; end
                    else if (cmd_tok==0 && rx_up=="P") begin cpu_running<=0; pending_cpu_cmd<=1; pending_cmd_val<=8'd2; tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="P"; tx_buf[3]<="A"; tx_buf[4]<="U"; tx_buf[5]<="S"; tx_buf[6]<="E"; tx_buf[7]<=" "; put_w20(8, cpu_pc_w20); tx_buf[18]<=8'h0A; tx_buf[19]<=8'h0D; tx_len<=20; tx_pos<=0; st<=ST_TX; end
                    else if (cmd_tok==0 && rx_up=="R") begin cpu_running<=1; pending_cpu_cmd<=1; pending_cmd_val<=8'd1; tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="R"; tx_buf[3]<="U"; tx_buf[4]<="N"; tx_buf[5]<=8'h0A; tx_buf[6]<=8'h0D; tx_len<=7; tx_pos<=0; st<=ST_TX; end
                    else if (cmd_tok==0 && rx_up=="S") begin cpu_running<=0; pending_cpu_cmd<=1; pending_cmd_val<=8'd3; tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="S"; tx_buf[3]<="T"; tx_buf[4]<="E"; tx_buf[5]<="P"; tx_buf[6]<=" "; put_w20(7, cpu_pc_w20); tx_buf[17]<=8'h0A; tx_buf[18]<=8'h0D; tx_len<=19; tx_pos<=0; st<=ST_TX; end
                    else if (cmd_tok==0 && rx_up=="T") begin cpu_running<=0; cpu_soft_rst_n<=0; wdog<=10'd64; st<=ST_RST; end
                    else if (cmd_tok==0 && (rx_up=="H" || s_axis_rx_tdata=="?")) begin tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_len<=2; tx_pos<=0; st<=ST_HLP; end
                    else if (rx_sp) begin if (cmd_tok!=0) begin acc_w20<=0; has_num<=0; st<=ST_A1; end end
                    else cmd_tok <= {cmd_tok[23:0], rx_up};
                end
                ST_A1: if (s_axis_rx_tvalid) begin
                    if (!rx_eol && s_axis_rx_tdata >= 8'h20) begin m_axis_tx_tdata <= s_axis_rx_tdata; m_axis_tx_tvalid <= 1; end
                    if (rx_eol) begin cmd_taddr<=acc_w20; tx_len<=0; tx_pos<=0; st<=ST_PR; end
                    else if (rx_sp && has_num) begin cmd_taddr<=acc_w20; cmd_raw_idx<=acc_non_u8; acc_w20<=0; has_num<=0; st<=(cmd_tok=="WM")?ST_WM:ST_A2; end
                    else if (is_non(rx_up)) begin acc_w20<={acc_w20[35:0], nval(rx_up)}; has_num<=1; end
                end
                ST_A2: if (s_axis_rx_tvalid) begin
                    if (!rx_eol && s_axis_rx_tdata >= 8'h20) begin m_axis_tx_tdata <= s_axis_rx_tdata; m_axis_tx_tvalid <= 1; end
                    if (rx_eol) begin
                        cnt_val<=acc_non_u8; pending_reg_wdata<=acc_u32;
                        if (cmd_tok=="DM") begin tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_len<=2; tx_pos<=0; st<=(acc_non_u8==0)?ST_PR:ST_TX; end
                        else if (cmd_tok=="WR") begin pending_reg_idx<=cmd_raw_idx; pending_cpu_cmd<=1; pending_cmd_val<=8'd6; tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="O"; tx_buf[3]<="K"; tx_buf[4]<=8'h0A; tx_buf[5]<=8'h0D; tx_len<=6; tx_pos<=0; st<=ST_TX; end
                        else st<=ST_PR;
                    end else if (is_non(rx_up)) acc_w20<={acc_w20[35:0], nval(rx_up)};
                end
                ST_WM: if (s_axis_rx_tvalid) begin
                    if (!rx_eol && s_axis_rx_tdata >= 8'h20) begin m_axis_tx_tdata <= s_axis_rx_tdata; m_axis_tx_tvalid <= 1; end
                    if (rx_eol || (rx_sp && has_num)) begin
                        if (has_num) begin cmd_twdata<=acc_w20; cdu_tbus_out<=cmd_taddr; cdu_tbus_as<=1; cdu_tbus_we<=1; cdu_tbus_valid<=1; tbus_phase<=0; wdog<=10'd1023; st<=rx_eol?ST_MWB:ST_MWT; end
                        else if (rx_eol) begin tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="O"; tx_buf[3]<="K"; tx_buf[4]<=8'h0A; tx_buf[5]<=8'h0D; tx_len<=6; tx_pos<=0; st<=ST_TX; end
                    end else if (is_non(rx_up)) begin acc_w20<={acc_w20[35:0], nval(rx_up)}; has_num<=1; end
                end
                ST_MWT, ST_MWB: begin
                    if (cdu_tbus_valid && cdu_tbus_ready) begin
                        if (!tbus_phase) begin cdu_tbus_out<=cmd_twdata; cdu_tbus_as<=0; tbus_phase<=1; end
                        else begin cdu_tbus_valid<=0; add_start<=1; end
                    end else if (cdu_tbus_valid && wdog==0) begin
                        cdu_tbus_valid<=0; wdog<=0; acc_w20<=0; has_num<=0;
                        tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="E"; tx_buf[3]<="R"; tx_buf[4]<="R"; tx_buf[5]<=8'h0A; tx_buf[6]<=8'h0D; tx_len<=7; tx_pos<=0; st<=ST_TX;
                    end else if (!cdu_tbus_valid && add_done) begin
                        wdog<=0; cmd_taddr<=add_sum_w20; acc_w20<=0; has_num<=0;
                        if (st==ST_MWB) begin tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="O"; tx_buf[3]<="K"; tx_buf[4]<=8'h0A; tx_buf[5]<=8'h0D; tx_len<=6; tx_pos<=0; st<=ST_TX; end else st<=ST_WM;
                    end else if (cdu_tbus_valid) wdog<=wdog-10'd1;
                end
                ST_MRD: begin cdu_tbus_out<=cmd_taddr; cdu_tbus_as<=1; cdu_tbus_we<=0; cdu_tbus_valid<=1; tbus_phase<=0; wdog<=10'd1023; st<=ST_RST; end
                ST_RST: if (cmd_tok=="DM") begin
                    if (cdu_tbus_valid && cdu_tbus_ready) begin
                        if (!tbus_phase) begin cdu_tbus_as<=0; tbus_phase<=1; end
                        else begin cdu_tbus_valid<=0; put_w20(0, cdu_tbus_in); add_start<=1; end
                    end else if ((!cdu_tbus_valid && add_done) || (cdu_tbus_valid && wdog==0)) begin
                        if (wdog==0) put_w20(0, !tbus_phase ? 40'hAA_AAAA_AAA1 : 40'hAA_AAAA_AAA2);
                        else if (|cdu_tbus_err) put_w20(0, {36'hAA_AAAA_AAA, cdu_tbus_err});
                        cdu_tbus_valid<=0; wdog<=0;
                        if (cnt_val==1) begin tx_buf[10]<=8'h0A; tx_buf[11]<=8'h0D; tx_len<=12; end else begin tx_buf[10]<=8'h20; tx_len<=11; end
                        tx_pos<=0; cmd_taddr<=add_sum_w20; cnt_val<=cnt_val-8'd1; st<=ST_TX;
                    end else if (cdu_tbus_valid) wdog<=wdog-10'd1;
                end else if (wdog!=0) wdog<=wdog-10'd1; else begin cpu_soft_rst_n<=1; tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="R"; tx_buf[3]<="S"; tx_buf[4]<="T"; tx_buf[5]<=8'h0A; tx_buf[6]<=8'h0D; tx_len<=7; tx_pos<=0; st<=ST_TX; end
                ST_RRD: if (wdog!=0) wdog<=wdog-10'd1; else begin put_w20(0, cpu_rrdata_w20); if (reg_idx==26) begin tx_buf[10]<=8'h0A; tx_buf[11]<=8'h0D; tx_len<=12; end else begin tx_buf[10]<=8'h20; tx_len<=11; end tx_pos<=0; reg_idx<=reg_idx+8'd1; pending_cpu_cmd<=1; pending_cmd_val<=8'd5; pending_reg_idx<=reg_idx+8'd1; wdog<=10'd1023; st<=ST_TX; end
                ST_TX: if (tx_pos < tx_len) begin m_axis_tx_tdata<=tx_buf[tx_pos]; m_axis_tx_tvalid<=1; tx_pos<=tx_pos+6'd1; end
                       else if (cmd_tok=="DM" && cnt_val>0) st<=ST_MRD; else if (cmd_tok=="DR" && reg_idx<27) st<=ST_RRD; else if (in_prompt) begin in_prompt<=0; st<=ST_CMD; end else st<=ST_PR;
                ST_HLP: if (tx_pos < 6'd50) begin m_axis_tx_tdata<=(tx_pos<2)?tx_buf[tx_pos]:HLP_STR[(tx_pos-2)*8 +: 8]; m_axis_tx_tvalid<=1; tx_pos<=tx_pos+6'd1; end else st<=ST_PR;
                ST_PR: begin tx_buf[0]<=8'h0A; tx_buf[1]<=8'h0D; tx_buf[2]<="T"; tx_buf[3]<="R"; tx_buf[4]<="V"; tx_buf[5]<="2"; tx_buf[6]<=">"; tx_len<=7; tx_pos<=0; cmd_tok<=0; in_prompt<=1; st<=ST_TX; end
            endcase
        end
    end

    // Фоновый поллинг состояния ядра CPU (PC, статус, регистры) через AXI4-Lite Debug
    reg cmd_latched;
    always @(posedge clk or negedge rst_sys_n) begin
        if (!rst_sys_n) begin poll_st<=0; cmd_ack_clr<=0; cmd_latched<=0; cpu_pc<=32'h79797979; cpu_status<=0; cpu_rrdata<=32'h79797979; m_cpu_awvalid<=0; m_cpu_wvalid<=0; m_cpu_bready<=1; m_cpu_arvalid<=0; m_cpu_rready<=1; end
        else begin
            cmd_ack_clr<=0;
            if (m_cpu_awvalid && m_cpu_awready) m_cpu_awvalid<=0; if (m_cpu_wvalid && m_cpu_wready) m_cpu_wvalid<=0; if (m_cpu_arvalid && m_cpu_arready) m_cpu_arvalid<=0;
            case (poll_st)
                0: begin cmd_latched<=pending_cpu_cmd; m_cpu_awaddr<=7'h10; m_cpu_wdata<={24'd0, pending_cpu_cmd?pending_cmd_val:8'd0}; m_cpu_awvalid<=1; m_cpu_wvalid<=1; poll_st<=1; end
                1: if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr<=7'h18; m_cpu_wdata<={24'd0, pending_reg_idx}; m_cpu_awvalid<=1; m_cpu_wvalid<=1; poll_st<=2; end
                2: if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr<=7'h20; m_cpu_wdata<=pending_reg_wdata; m_cpu_awvalid<=1; m_cpu_wvalid<=1; poll_st<=3; end
                3: if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr<=7'h00; m_cpu_wdata<={31'd0, cmd_latched}; m_cpu_awvalid<=1; m_cpu_wvalid<=1; if (cmd_latched) cmd_ack_clr<=1; poll_st<=4; end
                4: if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_araddr<=7'h38; m_cpu_arvalid<=1; poll_st<=5; end
                5: if (m_cpu_rvalid) begin cpu_pc<=m_cpu_rdata; m_cpu_araddr<=7'h48; m_cpu_arvalid<=1; poll_st<=6; end
                6: if (m_cpu_rvalid) begin cpu_status<=m_cpu_rdata[7:0]; m_cpu_araddr<=7'h28; m_cpu_arvalid<=1; poll_st<=7; end
                7: if (m_cpu_rvalid) begin cpu_rrdata<=m_cpu_rdata; poll_st<=0; end
                default: poll_st<=0;
            endcase
        end
    end
endmodule
`default_nettype wire
