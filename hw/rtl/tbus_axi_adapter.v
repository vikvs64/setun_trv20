`timescale 1ns / 1ps
`default_nettype none
module tbus_axi_adapter (
    input  wire        clk,
    input  wire        rst_n,
    // Порты от CDU (ap_none)
    input  wire [31:0] mcu_taddr,
    input  wire [31:0] mcu_twdata,
    input  wire [7:0]  mcu_twe,
    output reg  [31:0] mcu_trdata,
    input  wire [7:0]  cpu_dbg_cmd,
    input  wire [7:0]  cpu_dbg_reg_idx,
    input  wire [31:0] cpu_dbg_reg_wdata,
    output reg  [31:0] cpu_dbg_reg_rdata,
    output reg  [31:0] cpu_dbg_pc,
    output reg  [7:0]  cpu_dbg_status,
    // Прямой порт к Verilog-модулю trv20_mcu (1 такт BRAM)
    output reg  [31:0] mcu_bus_addr,
    output reg  [31:0] mcu_bus_wdata,
    output reg  [7:0]  mcu_bus_we,
    output reg         mcu_bus_req,
    input  wire [31:0] mcu_bus_rdata,
    input  wire        mcu_bus_ack,
    // AXI4-Lite Master -> CPU_DBG
    output reg  [6:0]  m_cpu_awaddr, output reg m_cpu_awvalid, input wire m_cpu_awready,
    output reg  [31:0] m_cpu_wdata,  output wire [3:0] m_cpu_wstrb, output reg m_cpu_wvalid, input wire m_cpu_wready,
    input  wire [1:0]  m_cpu_bresp,  input wire m_cpu_bvalid, output reg m_cpu_bready,
    output reg  [6:0]  m_cpu_araddr, output reg m_cpu_arvalid, input wire m_cpu_arready,
    input  wire [31:0] m_cpu_rdata,  input wire [1:0] m_cpu_rresp, input wire m_cpu_rvalid, output reg m_cpu_rready
);
    assign m_cpu_wstrb = 4'hF;

    reg [3:0] st;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= 0; mcu_trdata <= 32'h79797979; cpu_dbg_pc <= 32'h79797979; cpu_dbg_status <= 0; cpu_dbg_reg_rdata <= 32'h79797979;
            mcu_bus_req <= 0; mcu_bus_addr <= 32'h79797979; mcu_bus_wdata <= 0; mcu_bus_we <= 0;
            m_cpu_awvalid <= 0; m_cpu_wvalid <= 0; m_cpu_bready <= 1; m_cpu_arvalid <= 0; m_cpu_rready <= 1;
        end else begin
            mcu_bus_req <= 0;
            if (m_cpu_awvalid && m_cpu_awready) m_cpu_awvalid <= 0;
            if (m_cpu_wvalid  && m_cpu_wready)  m_cpu_wvalid  <= 0;
            if (m_cpu_arvalid && m_cpu_arready) m_cpu_arvalid <= 0;
            case (st)
                0: begin mcu_bus_addr <= mcu_taddr; mcu_bus_wdata <= mcu_twdata; mcu_bus_we <= mcu_twe; mcu_bus_req <= 1;
                         m_cpu_awaddr <= 7'h10; m_cpu_wdata <= {24'd0, cpu_dbg_cmd}; m_cpu_awvalid <= 1; m_cpu_wvalid <= 1; st <= 1; end
                1: begin if (mcu_bus_ack) mcu_trdata <= mcu_bus_rdata;
                         if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr <= 7'h18; m_cpu_wdata <= {24'd0, cpu_dbg_reg_idx}; m_cpu_awvalid <= 1; m_cpu_wvalid <= 1; st <= 2; end end
                2: begin if (mcu_bus_ack) mcu_trdata <= mcu_bus_rdata;
                         if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr <= 7'h20; m_cpu_wdata <= cpu_dbg_reg_wdata; m_cpu_awvalid <= 1; m_cpu_wvalid <= 1; st <= 3; end end
                3: begin if (mcu_bus_ack) mcu_trdata <= mcu_bus_rdata;
                         if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_awaddr <= 7'h00; m_cpu_wdata <= 32'h1; m_cpu_awvalid <= 1; m_cpu_wvalid <= 1; st <= 4; end end
                4: begin if (mcu_bus_ack) mcu_trdata <= mcu_bus_rdata;
                         if (!m_cpu_awvalid && !m_cpu_wvalid) begin m_cpu_araddr <= 7'h38; m_cpu_arvalid <= 1; st <= 5; end end
                5: begin if (mcu_bus_ack) mcu_trdata <= mcu_bus_rdata;
                         if (m_cpu_rvalid) begin cpu_dbg_pc <= m_cpu_rdata; m_cpu_araddr <= 7'h48; m_cpu_arvalid <= 1; st <= 6; end end
                6: begin if (mcu_bus_ack) mcu_trdata <= mcu_bus_rdata;
                         if (m_cpu_rvalid) begin cpu_dbg_status <= m_cpu_rdata[7:0]; m_cpu_araddr <= 7'h28; m_cpu_arvalid <= 1; st <= 7; end end
                7: begin if (mcu_bus_ack) mcu_trdata <= mcu_bus_rdata;
                         if (m_cpu_rvalid) begin cpu_dbg_reg_rdata <= m_cpu_rdata; st <= 0; end end
                default: st <= 0;
            endcase
        end
    end
endmodule
`default_nettype wire

