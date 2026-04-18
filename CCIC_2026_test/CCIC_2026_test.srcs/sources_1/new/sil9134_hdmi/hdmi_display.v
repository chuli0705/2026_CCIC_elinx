module hdmi_display(
    input               hdmi_clk,
    input               rst_n,
    input               data_req,
    input       [10:0]  pixel_xpos,
    input       [10:0]  pixel_ypos,

    output  reg [23:0]  pixel_data
    );

    //parameter define  
    parameter WHITE = 24'hffffff;  //白色
    parameter BLACK = 24'h000000;  //黑色
    parameter RED   = 24'hff0000;  //红色
    parameter GREEN = 24'h00ff00;  //绿色
    parameter BLUE  = 24'h0000ff;  //蓝色

    wire    [10:0]  h_disp;

    assign  h_disp=11'd640;

    //根据当前像素点坐标指定当前像素点颜色数据，在屏幕上显示彩条
    always @(posedge hdmi_clk or negedge rst_n) begin
        if(!rst_n)
            pixel_data <= BLACK;
        else begin
            if((pixel_xpos >= 11'd0) && (pixel_xpos < h_disp/5*1))
                pixel_data <= WHITE;
            else if((pixel_xpos >= h_disp/5*1) && (pixel_xpos < h_disp/5*2))    
                pixel_data <= BLACK;
            else if((pixel_xpos >= h_disp/5*2) && (pixel_xpos < h_disp/5*3))    
                pixel_data <= RED;   
            else if((pixel_xpos >= h_disp/5*3) && (pixel_xpos < h_disp/5*4))    
                pixel_data <= GREEN;                
            else
                pixel_data <= BLUE; 
        end    
    end
  
endmodule
