`timescale 1ns / 1ps
`default_nettype none

module trv20_tbus_adapter (
    input  wire        clk,
    input  wire        rst_n,

    // Сторона CPU: мультиплексированная 20-тритная шина (T-Bus-20)
    input  wire [39:0] tbus_out,
    output reg  [39:0] tbus_in,
    output reg  [3:0]  tbus_err,
    input  wire        tbus_as,
    input  wire        tbus_we,
    input  wire        tbus_valid,
    output reg         tbus_ready,

    // Сторона памяти и контроллеров: стандартный AXI4-Lite Master
    output reg  [31:0] m_axi_awaddr,
    output reg  [2:0]  m_axi_awprot,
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
    output reg  [2:0]  m_axi_arprot,
    output reg         m_axi_arvalid,
    input  wire        m_axi_arready,

    input  wire [31:0] m_axi_rdata,
    input  wire [1:0]  m_axi_rresp,
    input  wire        m_axi_rvalid,
    output reg         m_axi_rready
);
    assign m_axi_wstrb = 4'hF;

    // 2 двухпортовых модуля упаковки (1024 x 9 бит) -> 2 x RAMB18
    (* rom_style = "block" *) reg [8:0] enc_bram0 [0:1023];
    (* rom_style = "block" *) reg [8:0] enc_bram1 [0:1023];
    // 4 модуля распаковки (256 x 11 бит) -> 4 x RAMB18
    (* rom_style = "block" *) reg [10:0] dec_bram0 [0:255];
    (* rom_style = "block" *) reg [10:0] dec_bram1 [0:255];
    (* rom_style = "block" *) reg [10:0] dec_bram2 [0:255];
    (* rom_style = "block" *) reg [10:0] dec_bram3 [0:255];

    initial begin
        $readmemh("tbus_enc_lut.mem", enc_bram0);
        $readmemh("tbus_enc_lut.mem", enc_bram1);
        $readmemh("tbus_dec_lut.mem", dec_bram0);
        $readmemh("tbus_dec_lut.mem", dec_bram1);
        $readmemh("tbus_dec_lut.mem", dec_bram2);
        $readmemh("tbus_dec_lut.mem", dec_bram3);
    end

    reg [8:0]  enc0, enc1, enc2, enc3;
    reg [10:0] dec0, dec1, dec2, dec3;
    always @(posedge clk) begin
        enc0 <= enc_bram0[tbus_out[9:0]];
        enc1 <= enc_bram0[tbus_out[19:10]];
        enc2 <= enc_bram1[tbus_out[29:20]];
        enc3 <= enc_bram1[tbus_out[39:30]];
        dec0 <= dec_bram0[m_axi_rdata[7:0]];
        dec1 <= dec_bram1[m_axi_rdata[15:8]];
        dec2 <= dec_bram2[m_axi_rdata[23:16]];
        dec3 <= dec_bram3[m_axi_rdata[31:24]];
    end

    localparam [2:0] ST_IDLE      = 3'd0,
                     ST_ADDR_PACK = 3'd1,
                     ST_DATA_WAIT = 3'd2,
                     ST_DATA_PACK = 3'd3,
                     ST_AXI_WR    = 3'd4,
                     ST_AXI_RD    = 3'd5,
                     ST_RD_UNPACK = 3'd6;

    reg [2:0]  st;
    reg        lat_we;
    reg [31:0] lat_addr;
    wire [3:0] enc_err_vec = {enc3[8], enc2[8], enc1[8], enc0[8]};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= ST_IDLE; lat_we <= 1'b0; lat_addr <= 32'h79797979;
            tbus_in <= 40'h55_5555_5555; tbus_err <= 4'b0000; tbus_ready <= 1'b0;
            m_axi_awaddr <= 32'd0; m_axi_awprot <= 3'b000; m_axi_awvalid <= 1'b0;
            m_axi_wdata <= 32'd0; m_axi_wvalid <= 1'b0; m_axi_bready <= 1'b1;
            m_axi_araddr <= 32'd0; m_axi_arprot <= 3'b000; m_axi_arvalid <= 1'b0;
            m_axi_rready <= 1'b1;
        end else begin
            tbus_ready <= 1'b0;
            if (m_axi_awvalid && m_axi_awready) m_axi_awvalid <= 1'b0;
            if (m_axi_wvalid  && m_axi_wready)  m_axi_wvalid  <= 1'b0;
            if (m_axi_arvalid && m_axi_arready) m_axi_arvalid <= 1'b0;

            case (st)
                ST_IDLE: if (tbus_valid && tbus_as) begin
                    lat_we <= tbus_we;
                    st <= ST_ADDR_PACK; // 1 такт ожидания ENC_BRAM
                end
                ST_ADDR_PACK: begin
                    lat_addr <= {enc3[7:0], enc2[7:0], enc1[7:0], enc0[7:0]};
                    tbus_err <= enc_err_vec;
                    tbus_ready <= 1'b1;
                    if (|enc_err_vec) st <= ST_IDLE;
                    else if (lat_we)  st <= ST_DATA_WAIT;
                    else begin
                        m_axi_araddr <= {enc3[7:0], enc2[7:0], enc1[7:0], enc0[7:0]};
                        m_axi_arvalid <= 1'b1;
                        st <= ST_AXI_RD;
                    end
                end
                ST_DATA_WAIT: if (tbus_valid && !tbus_as) begin
                    st <= ST_DATA_PACK; // 1 такт ожидания ENC_BRAM для данных
                end
                ST_DATA_PACK: begin
                    tbus_err <= enc_err_vec;
                    if (|enc_err_vec) begin
                        tbus_ready <= 1'b1; st <= ST_IDLE;
                    end else begin
                        m_axi_awaddr <= lat_addr; m_axi_awvalid <= 1'b1;
                        m_axi_wdata  <= {enc3[7:0], enc2[7:0], enc1[7:0], enc0[7:0]};
                        m_axi_wvalid <= 1'b1;
                        st <= ST_AXI_WR;
                    end
                end
                ST_AXI_WR: if (!m_axi_awvalid && !m_axi_wvalid && m_axi_bvalid) begin
                    tbus_ready <= 1'b1; st <= ST_IDLE;
                end
                ST_AXI_RD: if (!m_axi_arvalid && m_axi_rvalid) begin
                    st <= ST_RD_UNPACK; // 1 такт ожидания 4 x DEC_BRAM
                end
                ST_RD_UNPACK: begin
                    tbus_in  <= {dec3[9:0], dec2[9:0], dec1[9:0], dec0[9:0]};
                    tbus_err <= {dec3[10], dec2[10], dec1[10], dec0[10]};
                    tbus_ready <= 1'b1;
                    st <= ST_IDLE;
                end
                default: st <= ST_IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire

