`timescale 1ns / 1ps

module tb_clock();

// 仿真加速参数：10ns周期、每5个时钟产生1个“1ms”使能、每4个“1ms”进1秒
parameter CLK_PERIOD       = 10;
parameter CLK_FREQUENCY    = 1000;
parameter CNT_FREQUENCY    = 200;
parameter MS_PER_SECOND    = 1000;
parameter S_MAX            = 60;
parameter M_MAX            = 60;
parameter H_MAX            = 24;

//复位信号持续时间
parameter RST_TIME = 3;

reg clk;
reg rst_n;
wire [7:0] seg;
wire [7:0] sel;


Clock #(
    .CLK_frequency(CLK_FREQUENCY),
    .CNT_frequency(CNT_FREQUENCY),
    .S_MAX(S_MAX),
    .M_MAX(M_MAX),
    .H_MAX(H_MAX),
    .MS_PER_SECOND(MS_PER_SECOND)
) uut_clock (
    .clk(clk),
    .rst_n(rst_n),
    .seg(seg),
    .sel(sel)
);

initial begin
    clk = 1'b0;
    forever #(CLK_PERIOD/2) clk = ~clk;
end

initial begin
    rst_n = 0;
    #(RST_TIME * CLK_PERIOD);
    rst_n = 1;

    //仿真1分钟
    #100000;
    $finish;
end

// 监视 clock 信号变化（显示仿真时间与时钟值）
always @(posedge clk) begin
    if (uut_clock.en) begin
        $display("T=%0t | H=%0d M=%0d S=%0d | clock=%h",
                 $time,
                 uut_clock.u_Clock_CNT.h_bin,
                 uut_clock.u_Clock_CNT.m_bin,
                 uut_clock.u_Clock_CNT.s_bin,
                 uut_clock.clock);
    end
end

endmodule
