`timescale 1 ps/ 1 ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 04-03-2026 18:18:52
// Design Name:
// Module Name: top
// Project Name:
// Target Devices:
// Tool Versions:
// Description:
//
// Dependencies:
//
// Revision:
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////


module top(
    input           sys_clk          ,
    input           sys_rst_n        ,  //用于启用pll时钟
	
	output 	[1:0]   led              ,  //led[1]反应PLL是否正常工作，led[0]反应摄像头是否工作

	//uart
	input           i_uart_rx        ,
    output          o_uart_tx        ,
	
	//ov5640
    input   [7:0]   ov5640_Data      ,
	input			ov5640_vsync     ,
	input			ov5640_href      ,
	input			ov5640_pclk      ,
	output			ov5640_xclk      ,
    output          ov5640_rst_n     ,
    output          ov5640_pwdn      ,
    output          ov5640_i2c_sclk  ,
    inout           ov5640_i2c_sdat  ,

	//sdram
	output          sdram_clk        ,
    output          sdram_cke        ,
    output          sdram_cs_n       ,
    output          sdram_ras_n      ,
    output          sdram_cas_n      ,
    output          sdram_we_n       ,
    output  [ 1:0]  sdram_bank       ,
    output  [12:0]  sdram_addr       ,
    inout   [15:0]  sdram_dq         ,
	
	//hdmi
	output          hdmi_clk         ,
    output  [23:0]  hdmi_data        ,
    output          hdmi_de          ,
    output          hdmi_hs          ,
    output          hdmi_vs          ,
    output          hdmi_rst_n       ,
    inout           hdmi_scl         ,
    inout           hdmi_sda      
);
	
	wire    clk_125m;
	wire    clk_125m_shift;
	wire    clk_50m;
	wire    clk_24m;
	wire    locked;
	wire    Init_Done;
	assign  ov5640_xclk = clk_24m;
	assign  led[1] = ~locked;
	assign  led[0] = ~Init_Done;
	
	
	pll_inst pll_inst(
		.areset ( !sys_rst_n     ),
		.inclk0 ( sys_clk        ),
		.c0     ( clk_125m       ),
		.c1     ( clk_24m        ),
		.c2     ( clk_50m        ),
		.c3     ( clk_125m_shift ),
		.locked ( locked         )
	);

	uart_rx uart_rx(
		.sys_clk  ( clk_50m                   ),
		.sys_rst  ( sys_rst_n                 ),
		.uartrx   ( i_uart_rx                 ),
		.rxdata   ( rxdata                    ),
		.rxdone   ( rxdone                    ) 
	);


	uart_tx#(
		.CLK_FRE       ( 50              ),
		.BAUD_RATE     ( 115200          ) 
	)uart_tx(
		.clk           ( clk_50m         ),// clock input
		.rst_n         ( sys_rst_n       ),// asynchronous reset input, low active
		.tx_data       ( 'h02            ),// data to send
		.tx_data_valid ( flag_fpga_ready ),// data to be sent is valid
		.tx_data_ready ( uart_ready      ),// send ready
		.tx_pin        ( o_uart_tx       ) // serial data output
	);
	
	parameter  IMAGE_WIDTH     = 640;   //图片宽度
	parameter  IMAGE_HEIGHT    = 480;   //图片高度(≤480)
	parameter  IMAGE_FLIP_EN   = 1;     //0：不翻转，1：上下翻转
	parameter  IMAGE_MIRROR_EN = 1;     //0：不镜像，1：左右镜像

	//摄像头初始化配置
	ov5640_init
   #(
	   .IMAGE_WIDTH       ( IMAGE_WIDTH     ),// 图片宽度
	   .IMAGE_HEIGHT      ( IMAGE_HEIGHT    ),// 图片高度
	   .IMAGE_FLIP_EN     ( IMAGE_FLIP_EN   ),// 0: 不翻转，1: 上下翻转
	   .IMAGE_MIRROR_EN   ( IMAGE_MIRROR_EN ) // 0: 不镜像，1: 左右镜像
   )camera_init
   (
       .Clk             ( clk_50m          ),
       .Rst_n           ( locked           ),
       .Init_Done       ( Init_Done        ),
       .ov5640_rst_n    ( ov5640_rst_n     ),
       .ov5640_pwdn     ( ov5640_pwdn      ),
       .ov5640_i2c_sclk ( ov5640_i2c_sclk  ),
       .ov5640_i2c_sdat ( ov5640_i2c_sdat  )
   );

   
	wire fifo_aclr;
	wire fifo_wrreq;
	wire [15:0] fifo_wrdata;
	
	DVP_Capture DVP_Capture(
		//input
		.Rst_n       ( Init_Done    ),
		.PCLK        ( ov5640_pclk  ),
		.Vsync       ( ov5640_vsync ),
		.Href        ( ov5640_href  ),
		.Data        ( ov5640_Data  ),
		//output
		.ImageState  ( fifo_aclr    ),
		.DataValid   ( fifo_wrreq   ),
		.DataPixel   ( fifo_wrdata  ),
		.DataHs      (),
		.DataVs      (),
		.Xaddr       (),
		.Yaddr       ()
	);

	
	wire [15:0] RGB_DATA;
	wire DataReq;
	wire sdram_init_done; //SDRAM初始化完成信号

	sdram_top sdram_top(
		.I_ref_clk           ( clk_125m        ),
		.I_out_clk           ( clk_125m_shift  ),
		.I_rst_n             ( locked          ),
		
		.I_fifo_wr_clk       ( ov5640_pclk     ),
		.I_fifo_wr_req       ( fifo_wrreq      ),
		.I_fifo_wr_data      ( fifo_wrdata     ),
		.I_fifo_wr_load      ( fifo_aclr       ),
		
		.I_wr_burst          ( 10'd256         ),  // 写入突发长度
		.I_wr_saddr          ( 24'd0           ),  // 写入起始地址: 0 
		.I_wr_eaddr          ( 24'd307200      ),  // 写入终止地址：640*480=307200
		
		.I_fifo_rd_clk       ( hdmi_clk        ),
		.I_fifo_rd_req       ( DataReq         ),
		.O_fifo_rd_data      ( RGB_DATA        ),
		.I_fifo_rd_load      ( hdmi_vs         ),
		
		.I_rd_burst          ( 10'd256         ),  // 读出突发长度
		.I_rd_saddr          ( 24'd0           ),  // 读出起始地址: 0 
		.I_rd_eaddr          ( 24'd307200      ),  // 读出终止地址：640*480=307200
		
		.I_sdram_rd_valid    ( 1'b1            ),
		.I_sdram_pingpang_en ( 1'b1            ),
		.O_sdram_init_done   ( sdram_init_done ),
		
		.O_sdram_clk         ( sdram_clk       ),
		.O_sdram_cke         ( sdram_cke       ),
		.O_sdram_cs_n        ( sdram_cs_n      ),
		.O_sdram_ras_n       ( sdram_ras_n     ),
		.O_sdram_cas_n       ( sdram_cas_n     ),
		.O_sdram_we_n        ( sdram_we_n      ),
		.O_sdram_bank        ( sdram_bank      ),
		.O_sdram_addr        ( sdram_addr      ),
		.IO_sdram_dq         ( sdram_dq        ),
		.O_sdram_dqm         ()
	);
	
	
	hdmi_ctrl hdmi_ctrl(
		.sys_clk    ( sys_clk    ),
		.sys_rst_n  ( sys_rst_n & sdram_init_done ),
		.pixel_data ({RGB_DATA[15:11],RGB_DATA[15:13],RGB_DATA[10:5],RGB_DATA[10:9],RGB_DATA[4:0],RGB_DATA[4:2]}),
		.data_req   ( DataReq    ),
		.hdmi_clk   ( hdmi_clk   ),
		.hdmi_data  ( hdmi_data  ),
		.hdmi_de    ( hdmi_de    ),
		.hdmi_hs    ( hdmi_hs    ),
		.hdmi_vs    ( hdmi_vs    ),
		.hdmi_rst_n ( hdmi_rst_n ),
		.hdmi_scl   ( hdmi_scl   ),
		.hdmi_sda   ( hdmi_sda   )
	);
	
endmodule
