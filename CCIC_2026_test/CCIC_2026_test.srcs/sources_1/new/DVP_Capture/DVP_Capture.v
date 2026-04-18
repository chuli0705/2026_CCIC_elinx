`timescale 1 ps/ 1 ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 03-26-2026 14:37:52
// Design Name:
// Module Name: DVP_Capture  (修复: 硬性截断每行 640 像素, 每帧 480 行)
//
// 修复内容:
//   原版 DataValid 只要 Href 高就无脑输出, 导致 OV5640 行末多余 byte 被计入,
//   累积出 "3 段斜笔" 症状. 本版在 Hcount 和 Vcount 基础上硬性截断.
//////////////////////////////////////////////////////////////////////////////////


module DVP_Capture(
    input           Rst_n         ,
    input           PCLK          ,
    input           Vsync         ,
    input           Href          ,
    input   [7:0]   Data          ,

    output  reg     wr_frame_done ,
    output  reg     ImageState    ,
    output          DataValid     ,
    output  [15:0]  DataPixel     ,
    output          DataHs        ,
    output          DataVs        ,
    output  [11:0]  Xaddr         ,
    output  [11:0]  Yaddr
);

    // 图像尺寸参数 (如需改分辨率在这里改)
    parameter IMAGE_W = 12'd640;
    parameter IMAGE_H = 12'd480;

    reg             r_Vsync;
    reg             r_Href;
    reg    [7:0]    r_Data;

    reg    [15:0]   r_DataPixel;
    reg             r_DataValid;
    reg             r_DataHs;
    reg             r_DataVs;
    reg    [12:0]   Hcount;
    reg    [11:0]   Vcount;
    reg    [3:0]    FrameCnt;

    reg             dump_frame;

    // ImageState: 捕获 VSYNC 上升沿的 1 拍脉冲
    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            ImageState <= 1'b0;
        else if (Vsync && !r_Vsync)
            ImageState <= 1'b1;
        else
            ImageState <= 1'b0;
    end

    // 打一拍
    always @(posedge PCLK) begin
        r_Vsync <= Vsync;
        r_Href  <= Href;
        r_Data  <= Data;
    end

    // 行内 byte 计数器
    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            Hcount <= 0;
        else if (r_Href)
            Hcount <= Hcount + 1'd1;
        else
            Hcount <= 0;
    end

    // 两个 byte 合并成一个 RGB565 像素
    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            r_DataPixel <= 0;
        else if (!Hcount[0])
            r_DataPixel[15:8] <= r_Data;
        else
            r_DataPixel[7:0] <= r_Data;
    end

    // ===================================================================
    // 关键修复: r_DataValid 硬性截断
    // 条件: Href 有效, 奇数 byte (Hcount[0]=1), 且 Xaddr < IMAGE_W, Yaddr < IMAGE_H
    // ===================================================================
    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            r_DataValid <= 0;
        else if (Hcount[0] && r_Href &&
                 (Hcount[12:1] < IMAGE_W) &&      // 每行只取前 640 像素
                 (Vcount < IMAGE_H))              // 每帧只取前 480 行
            r_DataValid <= 1;
        else
            r_DataValid <= 0;
    end

    always @(posedge PCLK) begin
        r_DataHs <= r_Href;
        r_DataVs <= ~r_Vsync;
    end

    // 行计数器: r_Href 下降沿 +1
    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            Vcount <= 0;
        else if (r_Vsync)
            Vcount <= 0;
        else if ({r_Href, Href} == 2'b10)   // r_Href 下降沿 (上一拍 1, 当前 0)
            Vcount <= Vcount + 1'd1;
        else
            Vcount <= Vcount;
    end

    assign Yaddr = Vcount;
    assign Xaddr = Hcount[12:1];

    // 丢弃前 10 帧, 等图像稳定
    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            FrameCnt <= 0;
        else if ({r_Vsync, Vsync} == 2'b01) begin
            if (FrameCnt >= 10)
                FrameCnt <= 4'd10;
            else
                FrameCnt <= FrameCnt + 1'd1;
        end
    end

    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            dump_frame <= 0;
        else if (FrameCnt >= 10)
            dump_frame <= 1'd1;
        else
            dump_frame <= 0;
    end

    // 帧完成脉冲 (未使用, 保持兼容)
    reg [18:0] pixel_cnt;
    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            pixel_cnt <= 19'd0;
        else if ({r_Vsync, Vsync} == 2'b01)
            pixel_cnt <= 19'd0;
        else if (DataValid)
            pixel_cnt <= pixel_cnt + 1'b1;
    end

    always @(posedge PCLK or negedge Rst_n) begin
        if (!Rst_n)
            wr_frame_done <= 1'b0;
        else
            wr_frame_done <= DataValid && (pixel_cnt == 19'd307199);
    end

    assign DataPixel = r_DataPixel;
    assign DataValid = r_DataValid & dump_frame;
    assign DataHs    = r_DataHs & dump_frame;
    assign DataVs    = r_DataVs & dump_frame;

endmodule