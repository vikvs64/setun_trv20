`timescale 1ns / 1ps
`default_nettype none

module trv20_cdu #(
    parameter [31:0] CPU_VER     = 32'h0001_0000,
    parameter [31:0] ISA_CAPS    = 32'h0000_0007,
    parameter [31:0] MEM_BRAM_KB = 32'd64,
    parameter [31:0] MEM_DDR_MB  = 32'd0,
    parameter [31:0] CACHE_INFO  = 32'd0,
    parameter [31:0] PERIPH_MASK = 32'h0000_0003,
    parameter [31:0] SYS_CLK_MHZ = 32'd100
) (
    input  wire        clk,
    input  wire        rst_sys_n,
    output wire        rst_cpu_n,
    output wire        heartbeat_led,
    // UART AXIS Bridge
    input  wire [7:0]  s_axis_rx_tdata,
    input  wire        s_axis_rx_tvalid,
    output wire        s_axis_rx_tready,
    output reg  [7:0]  m_axis_tx_tdata,
    output reg         m_axis_tx_tvalid,
    input  wire        m_axis_tx_tready,
    // AXI4-Lite Master -> SmartConnect (Память и периферия)
    output reg  [31:0] m_axi_mem_awaddr, output reg m_axi_mem_awvalid, input wire m_axi_mem_awready,
    output reg  [31:0] m_axi_mem_wdata,  output wire [3:0] m_axi_mem_wstrb, output reg m_axi_mem_wvalid, input wire m_axi_mem_wready,
    input  wire [1:0]  m_axi_mem_bresp,  input wire m_axi_mem_bvalid, output reg m_axi_mem_bready,
    output reg  [31:0] m_axi_mem_araddr, output reg m_axi_mem_arvalid, input wire m_axi_mem_arready,
    input  wire [31:0] m_axi_mem_rdata,  input wire [1:0] m_axi_mem_rresp, input wire m_axi_mem_rvalid, output reg m_axi_mem_rready,
    // AXI4-Lite Master -> CPU_DBG
    output reg  [6:0]  m_cpu_awaddr, output reg m_cpu_awvalid, input wire m_cpu_awready,
    output reg  [31:0] m_cpu_wdata,  output wire [3:0] m_cpu_wstrb, output reg m_cpu_wvalid, input wire m_cpu_wready,
    input  wire [1:0]  m_cpu_bresp,  input wire m_cpu_bvalid, output reg m_cpu_bready,
    output reg  [6:0]  m_cpu_araddr, output reg m_cpu_arvalid, input wire m_cpu_arready,
    input  wire [31:0] m_cpu_rdata,  input wire [1:0] m_cpu_rresp, input wire m_cpu_rvalid, output reg m_cpu_rready
);
    assign m_axi_mem_wstrb = 4'hF;
    assign m_cpu_wstrb     = 4'hF;

    reg [26:0] hb_cnt;
    reg        cpu_running, cpu_soft_rst_n;
    assign rst_cpu_n = rst_sys_n & cpu_soft_rst_n;
    always @(posedge clk or negedge rst_sys_n) begin
        if (!rst_sys_n) hb_cnt <= 27'd0;
        else            hb_cnt <= hb_cnt + 27'd1;
    end
    assign heartbeat_led = cpu_running ? hb_cnt[23] : hb_cnt[25];

    reg [31:0] cpu_pc, cpu_rrdata, cmd_addr, shift_buf, pending_reg_wdata;
    reg [7:0]  cpu_status, cmd_code, cmd_cnt, byte_idx, reg_idx, pending_cmd_val, pending_reg_idx;
    reg [3:0]  st, poll_st, info_idx;
    reg [8:0]  wdog_cnt;
    reg        cpu_alive, pending_cpu_cmd;

    reg [31:0] sys_info_word;
    always @(*) begin
        case (info_idx)
            4'd0: sys_info_word = 32'h54525632; // "TRV2"
            4'd1: sys_info_word = CPU_VER;
            4'd2: sys_info_word = ISA_CAPS;
            4'd3: sys_info_word = {8'd0, cpu_status, 5'd0, cpu_running, cpu_alive, rst_cpu_n};
            4'd4: sys_info_word = MEM_BRAM_KB;
            4'd5: sys_info_word = MEM_DDR_MB;
            4'd6: sys_info_word = CACHE_INFO;
            4'd7: sys_info_word = PERIPH_MASK;
            default: sys_info_word = SYS_CLK_MHZ;
        endcase
    end

    localparam [3:0] ST_IDLE = 4'd0, ST_RECV_ADDR = 4'd1, ST_RECV_CNT = 4'd2,
                     ST_MEM_RD_REQ = 4'd3, ST_MEM_RD_WAIT = 4'd4, ST_MEM_WR_DATA = 4'd5,
                     ST_MEM_WR_WAIT = 4'd6, ST_TX_BYTES = 4'd7, ST_SYS_INFO = 4'd8,
                     ST_REG_RD = 4'd9, ST_REG_WR = 4'd10, ST_SOFT_RST = 4'd11;

    assign s_axis_rx_tready = (!m_axis_tx_tvalid) && (
        st == ST_IDLE || st == ST_RECV_ADDR || st == ST_RECV_CNT || st == ST_MEM_WR_DATA || st == ST_REG_WR
    );

    always @(posedge clk or negedge rst_sys_n) begin
        if (!rst_sys_n) begin
            st <= ST_IDLE; m_axis_tx_tvalid <= 0; m_axis_tx_tdata <= 0; cpu_soft_rst_n <= 1; cpu_running <= 0;
            m_axi_mem_awvalid <= 0; m_axi_mem_wvalid <= 0; m_axi_mem_bready <= 1; m_axi_mem_arvalid <= 0; m_axi_mem_rready <= 1;
            pending_cpu_cmd <= 0; byte_idx <= 0; cmd_cnt <= 0; info_idx <= 0; wdog_cnt <= 0;
        end else begin
            if (m_axis_tx_tvalid && m_axis_tx_tready) m_axis_tx_tvalid <= 0;
            if (m_axi_mem_awvalid && m_axi_mem_awready) m_axi_mem_awvalid <= 0;
            if (m_axi_mem_wvalid  && m_axi_mem_wready)  m_axi_mem_wvalid  <= 0;
            if (m_axi_mem_arvalid && m_axi_mem_arready) m_axi_mem_arvalid <= 0;
            if (!m_axis_tx_tvalid) case (st)
                ST_IDLE: if (s_axis_rx_tvalid) begin
                    cmd_code <= s_axis_rx_tdata; byte_idx <= 0;
                    case (s_axis_rx_tdata)
                        8'h01: begin m_axis_tx_tdata <= 8'h54; m_axis_tx_tvalid <= 1; end
                        8'h02: begin cpu_running <= 0; pending_cpu_cmd <= 1; pending_cmd_val <= 8'd2; shift_buf <= {cpu_pc[23:0], 8'd0}; m_axis_tx_tdata <= cpu_status; m_axis_tx_tvalid <= 1; byte_idx <= 4; st <= ST_TX_BYTES; end
                        8'h03, 8'h08, 8'h09: begin cmd_cnt <= 4; st <= ST_RECV_ADDR; end
                        8'h04: begin cpu_running <= 1; pending_cpu_cmd <= 1; pending_cmd_val <= 8'd1; end
                        8'h05: begin cpu_running <= 0; cpu_soft_rst_n <= 0; wdog_cnt <= 9'd16; st <= ST_SOFT_RST; end
                        8'h06: begin reg_idx <= 0; pending_cpu_cmd <= 1; pending_cmd_val <= 8'd5; pending_reg_idx <= 0; wdog_cnt <= 9'd20; st <= ST_REG_RD; end
                        8'h07: begin cmd_cnt <= 5; st <= ST_REG_WR; end
                        8'h0A: begin info_idx <= 4'd1; shift_buf <= 32'h54525632; byte_idx <= 4; st <= ST_SYS_INFO; end
                        default: ;
                    endcase
                end
                ST_SOFT_RST: if (wdog_cnt != 0) wdog_cnt <= wdog_cnt - 9'd1;
                             else begin cpu_soft_rst_n <= 1; shift_buf <= 32'h79797979; m_axis_tx_tdata <= 8'h00; m_axis_tx_tvalid <= 1; byte_idx <= 4; st <= ST_TX_BYTES; end
                ST_RECV_ADDR: if (s_axis_rx_tvalid) begin
                    shift_buf <= {s_axis_rx_tdata, shift_buf[31:8]};
                    if (byte_idx == 3) begin cmd_addr <= {s_axis_rx_tdata, shift_buf[31:8]}; byte_idx <= 0;
                        if (cmd_code == 8'h03) begin cpu_running <= 1; pending_cpu_cmd <= 1; pending_cmd_val <= 8'd3; st <= ST_IDLE; end else st <= ST_RECV_CNT;
                    end else byte_idx <= byte_idx + 8'd1;
                end
                ST_RECV_CNT: if (s_axis_rx_tvalid) begin cmd_cnt <= s_axis_rx_tdata; byte_idx <= 0;
                    if (s_axis_rx_tdata == 0) begin if (cmd_code == 8'h09) begin m_axis_tx_tdata <= 8'h06; m_axis_tx_tvalid <= 1; end st <= ST_IDLE; end
                    else st <= (cmd_code == 8'h08) ? ST_MEM_RD_REQ : ST_MEM_WR_DATA;
                end
                ST_MEM_RD_REQ: begin m_axi_mem_araddr <= cmd_addr; m_axi_mem_arvalid <= 1; wdog_cnt <= 9'd255; st <= ST_MEM_RD_WAIT; end
                ST_MEM_RD_WAIT: if ((!m_axi_mem_arvalid && m_axi_mem_rvalid) || wdog_cnt == 0) begin shift_buf <= m_axi_mem_rvalid ? m_axi_mem_rdata : 32'hDEAD_BEEF; byte_idx <= 4; cmd_addr <= cmd_addr + 32'd4; cmd_cnt <= cmd_cnt - 8'd1; st <= ST_TX_BYTES; end else wdog_cnt <= wdog_cnt - 9'd1;
                ST_MEM_WR_DATA: if (s_axis_rx_tvalid) begin shift_buf <= {s_axis_rx_tdata, shift_buf[31:8]};
                    if (byte_idx == 3) begin m_axi_mem_awaddr <= cmd_addr; m_axi_mem_awvalid <= 1; m_axi_mem_wdata <= {s_axis_rx_tdata, shift_buf[31:8]}; m_axi_mem_wvalid <= 1; wdog_cnt <= 9'd255; st <= ST_MEM_WR_WAIT; end else byte_idx <= byte_idx + 8'd1;
                end
                ST_MEM_WR_WAIT: if ((!m_axi_mem_awvalid && !m_axi_mem_wvalid && m_axi_mem_bvalid) || wdog_cnt == 0) begin byte_idx <= 0; cmd_addr <= cmd_addr + 32'd4; cmd_cnt <= cmd_cnt - 8'd1;
                    if (cmd_cnt == 8'd1) begin m_axis_tx_tdata <= 8'h06; m_axis_tx_tvalid <= 1; st <= ST_IDLE; end else st <= ST_MEM_WR_DATA;
                end else wdog_cnt <= wdog_cnt - 9'd1;
                ST_TX_BYTES: if (byte_idx > 0) begin m_axis_tx_tdata <= shift_buf[7:0]; m_axis_tx_tvalid <= 1; shift_buf <= {8'd0, shift_buf[31:8]}; byte_idx <= byte_idx - 8'd1; end
                             else st <= (cmd_code == 8'h08 && cmd_cnt > 0) ? ST_MEM_RD_REQ : ((cmd_code == 8'h06 && reg_idx < 8'd27) ? ST_REG_RD : ST_IDLE);
                ST_SYS_INFO: if (byte_idx > 0) begin m_axis_tx_tdata <= shift_buf[7:0]; m_axis_tx_tvalid <= 1; shift_buf <= {8'd0, shift_buf[31:8]}; byte_idx <= byte_idx - 8'd1; end
                             else if (info_idx < 4'd8) begin info_idx <= info_idx + 4'd1; shift_buf <= sys_info_word; byte_idx <= 4; end else st <= ST_IDLE;
                ST_REG_RD: if (wdog_cnt != 0) wdog_cnt <= wdog_cnt - 9'd1;
                           else begin shift_buf <= cpu_rrdata; byte_idx <= 4; reg_idx <= reg_idx + 8'd1; pending_cpu_cmd <= 1; pending_cmd_val <= 8'd5; pending_reg_idx <= reg_idx + 8'd1; wdog_cnt <= 9'd16; st <= ST_TX_BYTES; end
                ST_REG_WR: if (s_axis_rx_tvalid) begin if (byte_idx == 0) pending_reg_idx <= s_axis_rx_tdata; else shift_buf <= {s_axis_rx_tdata, shift_buf[31:8]};
                    if (byte_idx == 4) begin pending_reg_wdata <= {s_axis_rx_tdata, shift_buf[31:8]}; pending_cpu_cmd <= 1; pending_cmd_val <= 8'd6; m_axis_tx_tdata <= 8'h06; m_axis_tx_tvalid <= 1; st <= ST_IDLE; end else byte_idx <= byte_idx + 8'd1;
                end
                default: st <= ST_IDLE;
            endcase
        end
    end

    always @(posedge clk or negedge rst_sys_n) begin
        if (!rst_sys_n) begin poll_st <= 0; cpu_alive <= 0; cpu_pc <= 32'h79797979; cpu_status <= 0; cpu_rrdata <= 32'h79797979; m_cpu_awvalid <= 0; m_cpu_wvalid <= 0; m_cpu_bready <= 1; m_cpu_arvalid <= 0; m_cpu_rready <= 1; end
        else begin
            if (m_cpu_awvalid && m_cpu_awready) m_cpu_awvalid <= 0; if (m_cpu_wvalid && m_cpu_wready) m_cpu_wvalid <= 0; if (m_cpu_arvalid && m_cpu_arready) m_cpu_arvalid <= 0;
            case (poll_st)
                0: begin m_cpu_awaddr <= 7'h10; m_cpu_wdata <= {24'd0, pending_cpu_cmd ? pending_cmd_val : 8'd0}; m_cpu_awvalid <= 1; m_cpu_wvalid <= 1; poll_st <= 1; end
                1: if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr <= 7'h18; m_cpu_wdata <= {24'd0, pending_reg_idx}; m_cpu_awvalid <= 1; m_cpu_wvalid <= 1; poll_st <= 2; end
                2: if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr <= 7'h20; m_cpu_wdata <= pending_reg_wdata; m_cpu_awvalid <= 1; m_cpu_wvalid <= 1; poll_st <= 3; end
                3: if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr <= 7'h00; m_cpu_wdata <= 32'h1; m_cpu_awvalid <= 1; m_cpu_wvalid <= 1; poll_st <= 4; end
                4: if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_araddr <= 7'h38; m_cpu_arvalid <= 1; poll_st <= 5; end
                5: if (m_cpu_rvalid) begin cpu_pc <= m_cpu_rdata; cpu_alive <= 1; m_cpu_araddr <= 7'h48; m_cpu_arvalid <= 1; poll_st <= 6; end
                6: if (m_cpu_rvalid) begin cpu_status <= m_cpu_rdata[7:0]; m_cpu_araddr <= 7'h28; m_cpu_arvalid <= 1; poll_st <= 7; end
                7: if (m_cpu_rvalid) begin cpu_rrdata <= m_cpu_rdata; poll_st <= 0; end
                default: poll_st <= 0;
            endcase
        end
    end
endmodule
`default_nettype wire

