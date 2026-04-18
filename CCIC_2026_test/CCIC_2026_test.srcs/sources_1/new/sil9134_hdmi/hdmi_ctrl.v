module hdmi_ctrl(
    input           sys_clk,
    input           sys_rst_n,     //用于启用pll时钟
    
	input   [23:0]  pixel_data,    //像素点数据
	output          data_req,
	
    output          hdmi_clk,
    output  [23:0]  hdmi_data,
    output          hdmi_de,
    output          hdmi_hs,
    output          hdmi_vs,
    output          hdmi_rst_n,
    inout           hdmi_scl,
    inout           hdmi_sda   
);

//wire                video_clk;
wire                clk_100mhz;
//wire                video_hs;
//wire                video_vs;
//wire                video_de;
wire                pll_locked;
wire    [9:0]       lut_index;
wire    [31:0]      lut_data;
//wire    [10:0]      pixel_xpos;
//wire    [10:0]      pixel_ypos;
//wire                data_req;

//wire    [23:0]      pixel_data;

//assign hdmi_clk = video_clk;
//assign hdmi_de = video_de;
//assign hdmi_hs = video_hs;
//assign hdmi_vs = video_vs;
assign hdmi_rst_n = pll_locked;

hdmi_driver hdmi_driver_u(
    .pixel_clk   (hdmi_clk  ),
    .sys_rst_n   (sys_rst_n ),
    .pixel_data  (pixel_data),
    .data_req    (data_req  ),
    .video_hs    (hdmi_hs   ),
    .video_vs    (hdmi_vs   ),
    .video_de    (hdmi_de   ),
    .video_rgb   (hdmi_data ),
	.pixel_xpos  (),
    .pixel_ypos  ()
);

//hdmi_display hdmi_display(
//    .hdmi_clk   (video_clk ),
//    .rst_n      (sys_rst_n ),
//    .data_req   (data_req  ),
//    .pixel_xpos (pixel_xpos),
//    .pixel_ypos (pixel_ypos),
//
//    .pixel_data (pixel_data)
//);

clk_gen clk_gen_inst(
    .areset     (~sys_rst_n),
    .inclk0     (sys_clk   ),
    .c0         (clk_100mhz),
    .c1         (hdmi_clk  ),
    .locked     (pll_locked)
);


	reg [23:0] rst_delay_cnt;
	
	always @(posedge clk_100mhz) begin
		if (~pll_locked)
			rst_delay_cnt <= 24'd0;
		else if (rst_delay_cnt < 24'd5_000_000) 
			rst_delay_cnt <= rst_delay_cnt + 1'b1;
	end

	wire i2c_start_n = (rst_delay_cnt == 24'd5_000_000);

//I2C master controller
i2c_config i2c_config_m0(
    .rst                        (~pll_locked              ),
    .clk                        (clk_100mhz               ),
    .clk_div_cnt                (16'd499                  ),
    .i2c_addr_2byte             (1'b0                     ),
    .lut_index                  (lut_index                ),
    .lut_dev_addr               (lut_data[31:24]          ),
    .lut_reg_addr               (lut_data[23:8]           ),
    .lut_reg_data               (lut_data[7:0]            ),
    .error                      (                         ),
    .done                       (                         ),
    .i2c_scl                    (hdmi_scl                 ),
    .i2c_sda                    (hdmi_sda                 )
);

//configure look-up table
lut_sil9134 lut_sil9134_m0(
    .lut_index                  (lut_index                ),
    .lut_data                   (lut_data                 )
); 

endmodule