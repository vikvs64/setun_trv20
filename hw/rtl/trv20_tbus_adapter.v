`timescale 1ns / 1ps
`default_nettype none

module trv20_tbus_adapter (
    input  wire        clk, input wire rst_n,
    // Порт CPU (T-Bus-20)
    input  wire [39:0] tbus_out, output reg [39:0] tbus_in, output reg [3:0] tbus_err,
    input  wire        tbus_as, input wire tbus_we, input wire tbus_valid, output reg tbus_ready,
    // Порт CDU (T-Bus-20)
    input  wire [39:0] cdu_tbus_out, output reg [39:0] cdu_tbus_in, output reg [3:0] cdu_tbus_err,
    input  wire        cdu_tbus_as, input wire cdu_tbus_we, input wire cdu_tbus_valid, output reg cdu_tbus_ready,
    // Выход AXI4-Lite
    output reg  [31:0] m_axi_awaddr, output wire [2:0] m_axi_awprot, output reg m_axi_awvalid, input wire m_axi_awready,
    output reg  [31:0] m_axi_wdata,  output wire [3:0] m_axi_wstrb,  output reg m_axi_wvalid,  input wire m_axi_wready,
    input  wire [1:0]  m_axi_bresp,  input  wire       m_axi_bvalid, output reg m_axi_bready,
    output reg  [31:0] m_axi_araddr, output wire [2:0] m_axi_arprot, output reg m_axi_arvalid, input wire m_axi_arready,
    input  wire [31:0] m_axi_rdata,  input  wire [1:0] m_axi_rresp,  input wire m_axi_rvalid,  output reg m_axi_rready
);
    assign m_axi_awprot = 3'b000; assign m_axi_arprot = 3'b000; assign m_axi_wstrb = 4'hF;

    reg        owner_cdu;
    reg  [2:0] st;
    wire       sel_cdu = (st == 3'd0) ? cdu_tbus_valid : owner_cdu;
    wire [39:0] mux_out   = sel_cdu ? cdu_tbus_out   : tbus_out;
    wire        mux_as    = sel_cdu ? cdu_tbus_as    : tbus_as;
    wire        mux_we    = sel_cdu ? cdu_tbus_we    : tbus_we;
    wire        mux_valid = sel_cdu ? cdu_tbus_valid : tbus_valid;

    wire [31:0] packed_w32;
    wire [39:0] sdata_w20;
    trv20_tryte_pack   u_pk (.w20(mux_out), .u32(packed_w32));
    trv20_tryte_unpack u_up (.u32(m_axi_rdata), .w20(sdata_w20));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st<=0; owner_cdu<=0; tbus_ready<=0; cdu_tbus_ready<=0;
            tbus_in<=40'h55_5555_5555; cdu_tbus_in<=40'h55_5555_5555; tbus_err<=0; cdu_tbus_err<=0;
            m_axi_awaddr<=0; m_axi_araddr<=0; m_axi_awvalid<=0; m_axi_wvalid<=0; m_axi_bready<=0; m_axi_arvalid<=0; m_axi_rready<=0;
        end else begin
            tbus_ready <= 0; cdu_tbus_ready <= 0;
            case (st)
                3'd0: if (mux_valid && mux_as) begin
                    owner_cdu <= cdu_tbus_valid;
                    m_axi_awaddr <= {packed_w32[29:0], 2'b00}; m_axi_araddr <= {packed_w32[29:0], 2'b00};
                    if (cdu_tbus_valid) cdu_tbus_ready <= 1; else tbus_ready <= 1;
                    st <= 3'd1;
                end
                3'd1: if (mux_valid && !mux_as) begin
                    if (mux_we) begin m_axi_awvalid <= 1; m_axi_wdata <= packed_w32; m_axi_wvalid <= 1; m_axi_bready <= 1; st <= 3'd2; end
                    else        begin m_axi_arvalid <= 1; m_axi_rready <= 1; st <= 3'd3; end
                end
                3'd2: begin
                    if (m_axi_awvalid && m_axi_awready) m_axi_awvalid <= 0;
                    if (m_axi_wvalid  && m_axi_wready)  m_axi_wvalid  <= 0;
                    if (m_axi_bvalid) begin m_axi_bready <= 0; if (owner_cdu) begin cdu_tbus_err<=(m_axi_bresp!=0)?4'd2:4'd0; cdu_tbus_ready<=1; end else begin tbus_err<=(m_axi_bresp!=0)?4'd2:4'd0; tbus_ready<=1; end st<=3'd0; end
                end
                3'd3: begin
                    if (m_axi_arvalid && m_axi_arready) m_axi_arvalid <= 0;
                    if (m_axi_rvalid) begin m_axi_rready <= 0; if (owner_cdu) begin cdu_tbus_in<=sdata_w20; cdu_tbus_err<=(m_axi_rresp!=0)?4'd2:4'd0; cdu_tbus_ready<=1; end else begin tbus_in<=sdata_w20; tbus_err<=(m_axi_rresp!=0)?4'd2:4'd0; tbus_ready<=1; end st<=3'd0; end
                end
            endcase
        end
    end
endmodule
`default_nettype wire
