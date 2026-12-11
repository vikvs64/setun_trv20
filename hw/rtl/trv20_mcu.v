`timescale 1ns / 1ps
module trv20_mcu (
    input  wire        clk,
    input  wire        rst_n,
    // Порт со стороны CDU (T-Bus на упакованных трайтах)
    input  wire [31:0] t_addr,
    input  wire [31:0] t_wdata,
    input  wire [7:0]  t_we,
    input  wire        t_req,
    output reg  [31:0] t_rdata,
    output reg         t_ack,
    // Стандартный AXI4-Lite Master -> AXI SmartConnect (BRAM / IO / DDR3)
    output reg  [31:0] m_axi_awaddr,
    output reg         m_axi_awvalid,
    input  wire        m_axi_awready,
    output reg  [31:0] m_axi_wdata,
    output wire [3:0]  m_axi_wstrb,
    output reg         m_axi_wvalid,
    input  wire        m_axi_wready,
    input  wire [1:0]  m_axi_bresp,
    input  wire        m_axi_bvalid,
    output reg         m_axi_bready,
    output reg  [31:0] m_axi_araddr,
    output reg         m_axi_arvalid,
    input  wire        m_axi_arready,
    input  wire [31:0] m_axi_rdata,
    input  wire [1:0]  m_axi_rresp,
    input  wire        m_axi_rvalid,
    output reg         m_axi_rready
);
    assign m_axi_wstrb = 4'hF;

    (* rom_style = "block" *) reg signed [15:0] tryte_rom_lo [0:255];
    (* rom_style = "block" *) reg signed [15:0] tryte_rom_hi [0:255];
    initial begin
        $readmemh("tryte_lut.mem", tryte_rom_lo);
        $readmemh("tryte_lut.mem", tryte_rom_hi);
    end

    reg signed [15:0] off_t0, off_t1;
    wire [31:0] base_win = (t_addr[31:24] > 8'd121) ? 32'h0100_0000 :
                           (t_addr[31:24] < 8'd121) ? 32'h1000_0000 : 32'h0000_0000;
    wire signed [23:0] word_off = {{8{off_t0[15]}}, off_t0} + (off_t1 * 24'sd243);
    wire [31:0] phys_addr = base_win + {word_off[21:0], 2'b00};

    reg [2:0] st;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= 0; t_ack <= 0; t_rdata <= 32'h79797979;
            off_t0 <= 0; off_t1 <= 0;
            m_axi_awvalid <= 0; m_axi_wvalid <= 0; m_axi_bready <= 1;
            m_axi_arvalid <= 0; m_axi_rready <= 1;
        end else begin
            off_t0 <= tryte_rom_lo[t_addr[7:0]];
            off_t1 <= tryte_rom_hi[t_addr[15:8]];
            t_ack  <= 0;
            if (m_axi_awvalid && m_axi_awready) m_axi_awvalid <= 0;
            if (m_axi_wvalid  && m_axi_wready)  m_axi_wvalid  <= 0;
            if (m_axi_arvalid && m_axi_arready) m_axi_arvalid <= 0;

            case (st)
                0: if (t_req) st <= 1;
                1: begin
                    if (t_we != 8'd0) begin
                        m_axi_awaddr <= phys_addr; m_axi_awvalid <= 1;
                        m_axi_wdata  <= t_wdata;   m_axi_wvalid  <= 1;
                        st <= 2;
                    end else begin
                        m_axi_araddr <= phys_addr; m_axi_arvalid <= 1;
                        st <= 3;
                    end
                end
                2: if (!m_axi_awvalid && !m_axi_wvalid && m_axi_bvalid) begin
                    t_rdata <= t_wdata; t_ack <= 1; st <= 0;
                end
                3: if (!m_axi_arvalid && m_axi_rvalid) begin
                    t_rdata <= m_axi_rdata; t_ack <= 1; st <= 0;
                end
                default: st <= 0;
            endcase
        end
    end
endmodule
