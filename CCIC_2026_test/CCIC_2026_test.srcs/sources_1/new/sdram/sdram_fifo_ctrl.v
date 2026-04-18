// ============================================================================
// sdram_fifo_ctrl.v  (125MHz 版本, 修正 bank 切换时机 + 宽脉冲 aclr)
// ----------------------------------------------------------------------------
// 修正的两个核心问题:
//   1. rd_bank 只在 HDMI 场消隐期切换 (fifo_rd_load_p 到达时锁存),
//      绝不在画面中间跟随 rw_bank_flag 实时翻转 —— 消除横向条带撕裂
//
//   2. aclr 从 1 拍展宽为 16 拍, 同时 aclr 期间挂起 SDRAM 读写请求,
//      避免 DCFIFO 指针亚稳态, 同时避免 SDRAM 状态机突发被打断
// ============================================================================

module sdram_fifo_ctrl(
    input   wire    I_ref_clk,
    input   wire    I_rst_n,

    // 写部分
    input   wire    I_fifo_wr_clk,
    input   wire    I_fifo_wr_req,
    input   wire    [15:0]I_fifo_wr_data,
    input   wire    [23:0]I_wr_saddr,
    input   wire    [23:0]I_wr_eaddr,
    input   wire    [9:0]I_wr_brust,
    input   wire    I_fifo_wr_load,

    output  reg     O_sdram_wr_req,
    input   wire    I_sdram_wr_ack,
    output  reg     [23:0]O_sdram_wr_addr,
    output  wire    [15:0]O_sdram_wr_data,

    // 读部分
    output  reg     O_sdram_rd_req,
    input   wire    I_sdram_rd_ack,
    output  reg     [23:0]O_sdram_rd_addr,
    input   wire    [15:0]I_sdram_rd_data,

    input   wire    I_fifo_rd_clk,
    input   wire    I_fifo_rd_req,
    output  wire    [15:0]O_fifo_rd_data,
    input   wire    [23:0]I_rd_saddr,
    input   wire    [23:0]I_rd_eaddr,
    input   wire    [9:0]I_rd_brust,
    input   wire    I_fifo_rd_load,

    // sdram
    input   wire    I_sdram_init_done,
    input   wire    I_sdram_rd_valid,
    input   wire    I_sdram_pingpang_en
);

    // 缓存与边沿检测
    reg fifo_wr_load_r1, fifo_wr_load_r2, fifo_wr_load_r3;
    reg fifo_rd_load_r1, fifo_rd_load_r2, fifo_rd_load_r3;
    reg sdram_wr_ack1, sdram_wr_ack2;
    reg sdram_rd_ack1, sdram_rd_ack2;
    reg sdram_rd_valid1, sdram_rd_valid2;

    wire fifo_wr_load_p;
    wire fifo_rd_load_p;
    wire sdram_wr_ack_n;
    wire sdram_rd_ack_n;

    wire [11:0]wr_fifo_use;
    wire [11:0]rd_fifo_use;

    // =========================================================================
    // 信号同步 (外部异步信号 -> 125MHz 参考时钟域)
    // =========================================================================
    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)begin
            fifo_wr_load_r1 <= 1'b0;
            fifo_wr_load_r2 <= 1'b0;
            fifo_wr_load_r3 <= 1'b0;
        end
        else begin
            fifo_wr_load_r1 <= I_fifo_wr_load;
            fifo_wr_load_r2 <= fifo_wr_load_r1;
            fifo_wr_load_r3 <= fifo_wr_load_r2;
        end
    end

    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)begin
            fifo_rd_load_r1 <= 1'b0;
            fifo_rd_load_r2 <= 1'b0;
            fifo_rd_load_r3 <= 1'b0;
        end
        else begin
            fifo_rd_load_r1 <= I_fifo_rd_load;
            fifo_rd_load_r2 <= fifo_rd_load_r1;
            fifo_rd_load_r3 <= fifo_rd_load_r2;
        end
    end

    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)begin
            sdram_wr_ack1 <= 1'b0;
            sdram_wr_ack2 <= 1'b0;
        end
        else begin
            sdram_wr_ack1 <= I_sdram_wr_ack;
            sdram_wr_ack2 <= sdram_wr_ack1;
        end
    end

    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)begin
            sdram_rd_ack1 <= 1'b0;
            sdram_rd_ack2 <= 1'b0;
        end
        else begin
            sdram_rd_ack1 <= I_sdram_rd_ack;
            sdram_rd_ack2 <= sdram_rd_ack1;
        end
    end

    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)begin
            sdram_rd_valid1 <= 1'b0;
            sdram_rd_valid2 <= 1'b0;
        end
        else begin
            sdram_rd_valid1 <= I_sdram_rd_valid;
            sdram_rd_valid2 <= sdram_rd_valid1;
        end
    end

    // 边沿检测 (用 r2/r3, 避免亚稳态影响)
    assign fifo_wr_load_p = (~fifo_wr_load_r3)&(fifo_wr_load_r2);
    assign fifo_rd_load_p = (~fifo_rd_load_r3)&(fifo_rd_load_r2);
    assign sdram_wr_ack_n = (sdram_wr_ack2)&(~sdram_wr_ack1);
    assign sdram_rd_ack_n = (sdram_rd_ack2)&(~sdram_rd_ack1);

    // =========================================================================
    // 核心改动 1: 宽脉冲 aclr (16 拍 125MHz = 128ns)
    // 写侧 pclk = 42MHz (~24ns), 128ns 内覆盖 5+ 拍 pclk
    // 读侧 hdmi_clk = 25.2MHz (~40ns), 128ns 内覆盖 3+ 拍 hdmi_clk
    // 满足 Altera DCFIFO 官方"aclr 至少覆盖较慢时钟 3 个周期"的要求
    // =========================================================================
    reg [4:0] wr_aclr_cnt;
    reg [4:0] rd_aclr_cnt;
    wire wr_aclr_wide;
    wire rd_aclr_wide;

    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)
            wr_aclr_cnt <= 5'd0;
        else if(fifo_wr_load_p)
            wr_aclr_cnt <= 5'd16;
        else if(wr_aclr_cnt > 5'd0)
            wr_aclr_cnt <= wr_aclr_cnt - 1'b1;
    end

    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)
            rd_aclr_cnt <= 5'd0;
        else if(fifo_rd_load_p)
            rd_aclr_cnt <= 5'd16;
        else if(rd_aclr_cnt > 5'd0)
            rd_aclr_cnt <= rd_aclr_cnt - 1'b1;
    end

    assign wr_aclr_wide = (wr_aclr_cnt != 5'd0);
    assign rd_aclr_wide = (rd_aclr_cnt != 5'd0);

    // =========================================================================
    // 核心改动 2: rw_bank_flag 翻转 + 写地址产生
    // =========================================================================
    reg rw_bank_flag;   // 摄像头当前正在写的 bank (0 或 1)

    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)begin
            O_sdram_wr_addr <= 24'd0;
            rw_bank_flag <= 1'b0;
        end
        else if(fifo_wr_load_p)begin
            if(I_sdram_pingpang_en)begin
                rw_bank_flag <= ~rw_bank_flag;
                O_sdram_wr_addr <= {~rw_bank_flag, I_wr_saddr[22:0]};
            end
            else begin
                rw_bank_flag <= 1'b0;
                O_sdram_wr_addr <= {1'b0, I_wr_saddr[22:0]};
            end
        end
        else if(sdram_wr_ack_n)begin
            if(O_sdram_wr_addr[22:0] < (I_wr_eaddr - I_wr_brust))
                O_sdram_wr_addr <= O_sdram_wr_addr + I_wr_brust;
            else
                O_sdram_wr_addr <= {rw_bank_flag, I_wr_saddr[22:0]};
        end
    end

    // =========================================================================
    // 核心改动 3: rd_bank 独立锁存, 只在 fifo_rd_load_p 这一拍采样
    // 这是消除"画面分段撕裂"的关键!
    // 画面显示过程中, rd_bank 保持不变, 即使 rw_bank_flag 翻转也不跟随
    // =========================================================================
    reg rd_bank_latched;

    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)
            rd_bank_latched <= 1'b1;   // 初始读另一个 bank (避开未写区)
        else if(fifo_rd_load_p && I_sdram_pingpang_en)
            rd_bank_latched <= ~rw_bank_flag;   // 只在 HDMI 新帧开始时采样一次
    end

    // =========================================================================
    // 读地址产生 (使用锁存的 rd_bank_latched, 不再实时跟随 rw_bank_flag)
    // =========================================================================
    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)
            O_sdram_rd_addr <= 24'd0;
        else if(fifo_rd_load_p)begin
            if(I_sdram_pingpang_en)
                O_sdram_rd_addr <= {~rw_bank_flag, I_rd_saddr[22:0]};
            else
                O_sdram_rd_addr <= {1'b0, I_rd_saddr[22:0]};
        end
        else if(sdram_rd_ack_n)begin
            if(O_sdram_rd_addr[22:0] < (I_rd_eaddr - I_rd_brust))
                O_sdram_rd_addr <= O_sdram_rd_addr + I_rd_brust;
            else begin
                if(I_sdram_pingpang_en)
                    O_sdram_rd_addr <= {rd_bank_latched, I_rd_saddr[22:0]};
                else
                    O_sdram_rd_addr <= {1'b0, I_rd_saddr[22:0]};
            end
        end
    end

    // =========================================================================
    // 核心改动 4: 读写请求产生, aclr 期间强制挂起
    // =========================================================================
    always@(posedge I_ref_clk or negedge I_rst_n)begin
        if(!I_rst_n)begin
            O_sdram_wr_req <= 1'b0;
            O_sdram_rd_req <= 1'b0;
        end
        else if(I_sdram_init_done)begin
            // aclr 期间, 绝对不发起读写请求 (防止 SDRAM 状态机卡死)
            if(wr_aclr_wide || rd_aclr_wide)begin
                O_sdram_wr_req <= 1'b0;
                O_sdram_rd_req <= 1'b0;
            end
            // 写优先: wr_fifo 攒够一个 burst 立即写
            else if(wr_fifo_use >= (I_wr_brust + 10'd2))begin
                O_sdram_wr_req <= 1'b1;
                O_sdram_rd_req <= 1'b0;
            end
            // 读: rd_fifo 剩余空间足够再装一个 burst (4096 - 3*256 = 3328)
            else if((rd_fifo_use < 12'd3328) && sdram_rd_valid2)begin
                O_sdram_wr_req <= 1'b0;
                O_sdram_rd_req <= 1'b1;
            end
            else begin
                O_sdram_wr_req <= 1'b0;
                O_sdram_rd_req <= 1'b0;
            end
        end
        else begin
            O_sdram_wr_req <= 1'b0;
            O_sdram_rd_req <= 1'b0;
        end
    end

    // =========================================================================
    // FIFO 实例化 (aclr 改为宽脉冲)
    // =========================================================================
    fifo_hdmi   fifo_hdmi(
        .wrclk   ( I_fifo_wr_clk ),
        .wrreq   ( I_fifo_wr_req ),
        .data    ( I_fifo_wr_data ),
        .rdclk   ( I_ref_clk ),
        .rdreq   ( I_sdram_wr_ack ),
        .q       ( O_sdram_wr_data ),
        .aclr    ( ~I_rst_n | wr_aclr_wide ),
        .rdusedw ( wr_fifo_use )
    );

    fifo_ov5640   fifo_ov5640(
        .wrclk   ( I_ref_clk ),
        .wrreq   ( I_sdram_rd_ack ),
        .data    ( I_sdram_rd_data ),
        .rdclk   ( I_fifo_rd_clk ),
        .rdreq   ( I_fifo_rd_req ),
        .q       ( O_fifo_rd_data ),
        .aclr    ( ~I_rst_n | rd_aclr_wide ),
        .wrusedw ( rd_fifo_use )
    );

endmodule