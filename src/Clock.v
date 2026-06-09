`include "digit8_digital_tube.v"
`timescale 1ns / 1ps

//1ms延时模块
module delay_ms #(
    parameter CLK_frequency = 100_000_000,          // 时钟频率--100MHz
    parameter CNT_frequency = 1000                  // 计数频率--1ms
    )(
    input clk,
    input rst_n,
    output reg en
    );

//相关参数
parameter MAX_CNT  = CLK_frequency / CNT_frequency - 1;
//中间变量
reg [27 - 1 : 0] cnt;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)begin
        en <= 1'b0;
        cnt <= 0;
    end
    else if(cnt >= MAX_CNT) begin
        cnt <= 0;
        en <= 1'b1;
    end
    else begin
        cnt <= cnt + 1'b1;
        en <= 1'b0;
    end
end

endmodule


//时钟模块---负责ms-s-m-h的逻辑处理
module Clock_CNT #(
    parameter S_MAX = 59,               // 秒计数最大值：默认0~59
    parameter M_MAX = 59,               // 分计数最大值：默认0~59
    parameter H_MAX = 23,               // 时计数最大值：默认0~23
    parameter MS_PER_SECOND = 1000      // 1秒包含的1ms脉冲数
)(
    input clk,
    input rst_n,
    input en,
    output reg [32 - 1 : 0] clock
);

// 内部二进制计数器
    reg [6-1:0] h_bin;
    reg [6-1:0] m_bin;
    reg [6-1:0] s_bin;

// 计数器定义
    reg [16-1:0] cnt_ms;  // 毫秒计数器

// 计数器标志变量
    wire add_cnt_ms;
    wire add_s;
    wire add_m;
    wire add_h;

// 计数器结束标志
    wire end_cnt_ms;
    wire end_s;
    wire end_m;
    wire end_h;
//时，分，秒的个位和十位
    reg [4-1:0] h_tens;  // 时 十位
    reg [4-1:0] h_ones;  // 时 个位
    reg [4-1:0] m_tens;  // 分 十位
    reg [4-1:0] m_ones;  // 分 个位
    reg [4-1:0] s_tens;  // 秒 十位
    reg [4-1:0] s_ones;  // 秒 个位

// cnt_ms 计数器逻辑：收到MS_PER_SECOND个1ms脉冲后产生1秒进位
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        cnt_ms <= 0;
    end
    else if(end_cnt_ms) begin
        cnt_ms <= 0;
    end
    else if(add_cnt_ms) begin
        cnt_ms <= cnt_ms + 1'b1;
    end
end

assign add_cnt_ms = (en == 1'b1);
assign end_cnt_ms = add_cnt_ms && (cnt_ms >= MS_PER_SECOND - 1);

// s 计数器逻辑 (秒：0~S_MAX)
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        s_bin <= 0;
    end
    else if(end_s) begin
        s_bin <= 0;
    end
    else if(add_s) begin
        s_bin <= s_bin + 1'b1;
    end
end

assign add_s = end_cnt_ms;
assign end_s = (s_bin >= S_MAX) && add_s;

// m 计数器逻辑 (分：0~M_MAX)
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        m_bin <= 0;
    end
    else if(end_m) begin
        m_bin <= 0;
    end
    else if(add_m) begin
        m_bin <= m_bin + 1'b1;
    end
end

assign add_m = end_s;
assign end_m = (m_bin >= M_MAX) && add_m;

// h 计数器逻辑 (时：0~H_MAX)
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        h_bin <= 0;
    end
    else if(end_h) begin
        h_bin <= 0;
    end
    else if(add_h) begin
        h_bin <= h_bin + 1'b1;
    end
end

assign add_h = end_m;
assign end_h = (h_bin >= H_MAX) && add_h;

// 二进制转BCD：拆分为十位和个位，并组合成“HH-MM-SS”八位显示数据
always @(*) begin
    s_tens = s_bin / 10;
    s_ones = s_bin % 10;
    m_tens = m_bin / 10;
    m_ones = m_bin % 10;
    h_tens = h_bin / 10;
    h_ones = h_bin % 10;

    clock[32 - 1 : 28] = h_tens;
    clock[28 - 1 : 24] = h_ones;
    clock[24 - 1 : 20] = 4'hF;
    clock[20 - 1 : 16] = m_tens;
    clock[16 - 1 : 12] = m_ones;
    clock[12 - 1 : 8]  = 4'hF;
    clock[8 - 1 : 4]   = s_tens;
    clock[4 - 1 : 0]   = s_ones;
end

endmodule

//顶层时钟模块
module Clock #(
    parameter CLK_frequency = 100_000_000,
    parameter CNT_frequency = 1000,
    parameter S_MAX = 59,
    parameter M_MAX = 59,
    parameter H_MAX = 23,
    parameter MS_PER_SECOND = 1000
)(
    input clk,
    input rst_n,
    output [8 - 1 : 0] seg,
    output [8 - 1 : 0] sel
);

//中间变量
wire en;                    //1ms标志
wire [32 - 1 : 0] clock;    //当前时间（HH-MM-SS）

delay_ms #(
    .CLK_frequency(CLK_frequency),
    .CNT_frequency(CNT_frequency)
) u_delay_ms(
    .clk(clk),
    .rst_n(rst_n),
    .en(en)
);

Clock_CNT #(
    .S_MAX(S_MAX),
    .M_MAX(M_MAX),
    .H_MAX(H_MAX),
    .MS_PER_SECOND(MS_PER_SECOND)
) u_Clock_CNT(
    .clk(clk),
    .rst_n(rst_n),
    .en(en),
    .clock(clock)
);

digit8_digital_tube u_digit8_digital_tube(
    .en(en),
    .clk(clk),
    .rst_n(rst_n),
    .data(clock),
    .seg(seg),
    .sel(sel)
);

endmodule //Clock


