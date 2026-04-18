`timescale 1ns / 1ps

module uart_rx(
    input                   sys_clk ,
    input                   sys_rst ,
    input                   uartrx  ,

    output reg    [ 7: 0]   rxdata  ,
    output reg              rxdone                      
);


	reg           rx_d0   ;
	reg           rx_d1   ;
	reg  [11: 0]  clk_cnt ;
	reg           rx_flag ;
	reg  [ 3: 0]  rx_cnt  ;
	reg  [ 7: 0]  data    ;
	wire          start_flag = (~rx_d0)&rx_d1   ;

	parameter     SYSCLK     = 50_000_000;
	parameter     BAUDS      = 115200;
	parameter     BCNT       = SYSCLK/BAUDS;

	always @(posedge sys_clk)begin
		if(!sys_rst)begin
			rx_d0 <= 0;
			rx_d1 <= 0;
		end else begin
			rx_d0 <= uartrx;
			rx_d1 <= rx_d0;
		end
	end

	always @(posedge sys_clk)begin
		if(!sys_rst)
			clk_cnt <= 0;
		else if(rx_flag && clk_cnt<BCNT-1)
			clk_cnt <= clk_cnt+1;
		else
			clk_cnt <= 0;
	end

	always @(posedge sys_clk)begin
		if(!sys_rst)
			rx_flag <= 0;
		else if(start_flag==1)
			rx_flag <= 1;
		else if(rx_cnt==9 && clk_cnt==BCNT/2)
			rx_flag <= 0;
		else
			rx_flag <= rx_flag;
	end

	always @(posedge sys_clk)begin
		if(!sys_rst)
			rx_cnt <= 0;
		else if(rx_flag)begin
			if(clk_cnt==BCNT/2)
				rx_cnt <= rx_cnt+1;
			else
				rx_cnt <= rx_cnt;
		end else
			rx_cnt <= 0;
	end

	always @(posedge sys_clk)begin
		if(!sys_rst)
			data <= 0;
		else if(rx_flag)begin
			if(clk_cnt==BCNT/2)begin
				case (rx_cnt)
					4'd1:data[0]<=uartrx;
					4'd2:data[1]<=uartrx;
					4'd3:data[2]<=uartrx;
					4'd4:data[3]<=uartrx;
					4'd5:data[4]<=uartrx;
					4'd6:data[5]<=uartrx;
					4'd7:data[6]<=uartrx;
					4'd8:data[7]<=uartrx;
				default: ;
				endcase
			end else
				data <= data;
		end else
				data <= 0;
	end
	
	always @(posedge sys_clk)begin
		if(!sys_rst)begin
				rxdone <= 0;
				rxdata <= 0;
		end else if(rx_cnt==9)begin
				if(clk_cnt<BCNT/2)begin
					rxdone <= 1;
					rxdata <= data;
				end else begin
					rxdone <= rxdone;
					rxdata <= rxdata;
				end
		end else begin
				rxdone <= 0;
				rxdata <= 0;
		end
	end

endmodule