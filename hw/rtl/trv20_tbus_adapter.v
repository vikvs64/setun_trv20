`timescale 1ns / 1ps
`default_nettype none

module trv20_tbus_adapter (
    input  wire        clk, input wire rst_n,
    input  wire [39:0] tbus_out, output reg [39:0] tbus_in, output reg [3:0] tbus_err,
    input  wire        tbus_as, input wire tbus_we, input wire tbus_valid, output reg tbus_ready,
    output reg  [31:0] m_axi_awaddr, output wire [2:0] m_axi_awprot, output reg m_axi_awvalid, input wire m_axi_awready,
    output reg  [31:0] m_axi_wdata,  output wire [3:0] m_axi_wstrb,  output reg m_axi_wvalid,  input wire m_axi_wready,
    input  wire [1:0]  m_axi_bresp,  input  wire       m_axi_bvalid, output reg m_axi_bready,
    output reg  [31:0] m_axi_araddr, output wire [2:0] m_axi_arprot, output reg m_axi_arvalid, input wire m_axi_arready,
    input  wire [31:0] m_axi_rdata,  input  wire [1:0] m_axi_rresp,  input wire m_axi_rvalid,  output reg m_axi_rready
);
    assign m_axi_awprot = 3'b000; assign m_axi_arprot = 3'b000; assign m_axi_wstrb = 4'hF;

    function [7:0] utryte_pack(input [9:0] tr5);
        utryte_pack = {6'd0, tr5[1:0]} + ({6'd0, tr5[3:2]} * 8'd3) + ({6'd0, tr5[5:4]} * 8'd9)
                    + ({6'd0, tr5[7:6]} * 8'd27) + ({6'd0, tr5[9:8]} * 8'd81);
    endfunction

    wire [31:0] uaddr_w32 = {utryte_pack(tbus_out[39:30]), utryte_pack(tbus_out[29:20]), utryte_pack(tbus_out[19:10]), utryte_pack(tbus_out[9:0])};
    wire [31:0] sdata_w32;
    wire [39:0] sdata_w20;
    trv20_tryte_pack   u_pk (.w20(tbus_out), .u32(sdata_w32));
    trv20_tryte_unpack u_up (.u32(m_axi_rdata), .w20(sdata_w20));

    reg [2:0] st;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=0; tbus_ready<=0; tbus_in<=40'h55_5555_5555; tbus_err<=0;
            m_axi_awaddr<=0; m_axi_araddr<=0; m_axi_awvalid<=0; m_axi_wvalid<=0; m_axi_bready<=0; m_axi_arvalid<=0; m_axi_rready<=0;
        end else begin
            tbus_ready <= 0;
            case (st)
                3'd0: if (tbus_valid && tbus_as) begin
                    m_axi_awaddr <= {uaddr_w32[29:0], 2'b00}; m_axi_araddr <= {uaddr_w32[29:0], 2'b00};
                    tbus_ready <= 1; st <= 3'd1;
                end
                3'd1: if (tbus_valid && !tbus_as) begin
                    if (tbus_we) begin m_axi_awvalid <= 1; m_axi_wdata <= sdata_w32; m_axi_wvalid <= 1; m_axi_bready <= 1; st <= 3'd2; end
                    else         begin m_axi_arvalid <= 1; m_axi_rready <= 1; st <= 3'd3; end
                end
                3'd2: begin
                    if (m_axi_awvalid && m_axi_awready) m_axi_awvalid <= 0;
                    if (m_axi_wvalid  && m_axi_wready)  m_axi_wvalid  <= 0;
                    if (m_axi_bvalid) begin m_axi_bready <= 0; tbus_err <= (m_axi_bresp!=0)?4'd2:4'd0; tbus_ready <= 1; st <= 3'd0; end
                end
                3'd3: begin
                    if (m_axi_arvalid && m_axi_arready) m_axi_arvalid <= 0;
                    if (m_axi_rvalid) begin $display("[TBUS] araddr=0x%08X rdata=0x%08X sdata_w20=0x%010X", m_axi_araddr, m_axi_rdata, sdata_w20); m_axi_rready <= 0; tbus_in <= sdata_w20; tbus_err <= (m_axi_rresp!=0)?4'd2:4'd0; tbus_ready <= 1; st <= 3'd0; end
                end
            endcase
        end
    end
endmodule
`default_nettype wire
