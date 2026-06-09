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
    input [2 - 1 : 0] mode,
    input pos_key,
    input num_key,
    input enter_key,
    output reg [32 - 1 : 0] clock
);

// 内部二进制计数器
reg [6-1:0] h_bin;
reg [6-1:0] m_bin;
reg [6-1:0] s_bin;

//当前时间暂存BCD
reg [32 - 1 : 0] time_temp;
reg [3 - 1 : 0] pos;
reg num_key_d;
reg pos_key_d;
reg enter_key_d;

wire num_key_press;
wire pos_key_press;
wire enter_key_press;

assign num_key_press = num_key_d && !num_key;
assign pos_key_press = pos_key_d && !pos_key;
assign enter_key_press = enter_key_d && !enter_key;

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

//cnt_ms 计数器逻辑：收到MS_PER_SECOND个1ms脉冲后产生1秒进位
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

assign add_cnt_ms = (en == 1'b1) && (mode == 2'b00);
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

assign add_s = end_cnt_ms && (mode == 2'b00);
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

assign add_m = end_s && (mode == 2'b00);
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

assign add_h = end_m && (mode == 2'b00);
assign end_h = (h_bin >= H_MAX) && add_h;

// 校准当前时间
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        pos <= 0;
        num_key_d <= 1'b1;
        pos_key_d <= 1'b1;
        enter_key_d <= 1'b1;
        time_temp <= 32'h00A00A00;
    end
    else begin
        num_key_d <= num_key;
        pos_key_d <= pos_key;
        enter_key_d <= enter_key;

        if(mode == 2'b10) begin
            if(pos_key_press) begin
                pos <= pos + 1'b1;
            end
            else if(num_key_press) begin
                case(pos)
                    3'h0: begin
                        if(time_temp[4 - 1 : 0] >= 4'd9)
                            time_temp[4 - 1 : 0] <= 4'd0;
                        else
                            time_temp[4 - 1 : 0] <= time_temp[4 - 1 : 0] + 1'b1;
                    end
                    3'h1: begin
                        if(time_temp[8 - 1 : 4] >= 4'd5)
                            time_temp[8 - 1 : 4] <= 4'd0;
                        else
                            time_temp[8 - 1 : 4] <= time_temp[8 - 1 : 4] + 1'b1;
                    end
                    3'h2: time_temp[12 - 1 : 8] <= 4'hA;
                    3'h3: begin
                        if(time_temp[16 - 1 : 12] >= 4'd9)
                            time_temp[16 - 1 : 12] <= 4'd0;
                        else
                            time_temp[16 - 1 : 12] <= time_temp[16 - 1 : 12] + 1'b1;
                    end
                    3'h4: begin
                        if(time_temp[20 - 1 : 16] >= 4'd5)
                            time_temp[20 - 1 : 16] <= 4'd0;
                        else
                            time_temp[20 - 1 : 16] <= time_temp[20 - 1 : 16] + 1'b1;
                    end
                    3'h5: time_temp[24 - 1 : 20] <= 4'hA;
                    3'h6: begin
                        if((time_temp[32 - 1 : 28] >= 4'd2) && (time_temp[28 - 1 : 24] >= 4'd3))
                            time_temp[28 - 1 : 24] <= 4'd0;
                        else if(time_temp[28 - 1 : 24] >= 4'd9)
                            time_temp[28 - 1 : 24] <= 4'd0;
                        else
                            time_temp[28 - 1 : 24] <= time_temp[28 - 1 : 24] + 1'b1;
                    end
                    3'h7: begin
                        if(time_temp[32 - 1 : 28] >= 4'd2)
                            time_temp[32 - 1 : 28] <= 4'd0;
                        else
                            time_temp[32 - 1 : 28] <= time_temp[32 - 1 : 28] + 1'b1;

                        if((time_temp[32 - 1 : 28] == 4'd1) && (time_temp[28 - 1 : 24] > 4'd3))
                            time_temp[28 - 1 : 24] <= 4'd3;
                    end
                    default: time_temp <= 32'h00A00A00;
                endcase
            end
            else if(enter_key_press) begin
                // 确认设置：将BCD转换为二进制加载到计数器，并归零毫秒计数器
                s_bin <= time_temp[7:4] * 4'd10 + time_temp[3:0];
                m_bin <= time_temp[19:16] * 4'd10 + time_temp[15:12];
                h_bin <= time_temp[31:28] * 4'd10 + time_temp[27:24];
                cnt_ms <= 0;
            end
        end
    end
end

// 组合输出：将当前计数值转换为HH-MM-SS显示数据
always @(*) begin
    s_tens = s_bin / 10;
    s_ones = s_bin % 10;
    m_tens = m_bin / 10;
    m_ones = m_bin % 10;
    h_tens = h_bin / 10;
    h_ones = h_bin % 10;

    clock[32 - 1 : 28] = h_tens;
    clock[28 - 1 : 24] = h_ones;
    clock[24 - 1 : 20] = 4'hA;
    clock[20 - 1 : 16] = m_tens;
    clock[16 - 1 : 12] = m_ones;
    clock[12 - 1 : 8]  = 4'hA;
    clock[8 - 1 : 4]   = s_tens;
    clock[4 - 1 : 0]   = s_ones;
end

endmodule




//闹钟设置模块
module set_alarm (
    input clk,
    input rst_n,
    input num_key,
    input pos_key,
    input [2 - 1 : 0] mode,
    output reg [32 - 1 : 0] alarm
);

reg [3 - 1 : 0] pos;
reg num_key_d;
reg pos_key_d;

wire num_key_press;
wire pos_key_press;

assign num_key_press = num_key_d && !num_key;
assign pos_key_press = pos_key_d && !pos_key;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        pos <= 0;
        num_key_d <= 1'b1;
        pos_key_d <= 1'b1;
        alarm <= 32'h00A00A00;
    end
    else begin
        num_key_d <= num_key;
        pos_key_d <= pos_key;

        if(mode == 2'b01) begin
            if(pos_key_press) begin
                pos <= pos + 1'b1;
            end
            else if(num_key_press) begin
                case(pos)
                    3'h0: begin
                        if(alarm[4 - 1 : 0] >= 4'd9)
                            alarm[4 - 1 : 0] <= 4'd0;
                        else
                            alarm[4 - 1 : 0] <= alarm[4 - 1 : 0] + 1'b1;
                    end
                    3'h1: begin
                        if(alarm[8 - 1 : 4] >= 4'd5)
                            alarm[8 - 1 : 4] <= 4'd0;
                        else
                            alarm[8 - 1 : 4] <= alarm[8 - 1 : 4] + 1'b1;
                    end
                    3'h2: alarm[12 - 1 : 8] <= 4'hA;
                    3'h3: begin
                        if(alarm[16 - 1 : 12] >= 4'd9)
                            alarm[16 - 1 : 12] <= 4'd0;
                        else
                            alarm[16 - 1 : 12] <= alarm[16 - 1 : 12] + 1'b1;
                    end
                    3'h4: begin
                        if(alarm[20 - 1 : 16] >= 4'd5)
                            alarm[20 - 1 : 16] <= 4'd0;
                        else
                            alarm[20 - 1 : 16] <= alarm[20 - 1 : 16] + 1'b1;
                    end
                    3'h5: alarm[24 - 1 : 20] <= 4'hA;
                    3'h6: begin
                        if((alarm[32 - 1 : 28] >= 4'd2) && (alarm[28 - 1 : 24] >= 4'd3))
                            alarm[28 - 1 : 24] <= 4'd0;
                        else if(alarm[28 - 1 : 24] >= 4'd9)
                            alarm[28 - 1 : 24] <= 4'd0;
                        else
                            alarm[28 - 1 : 24] <= alarm[28 - 1 : 24] + 1'b1;
                    end
                    3'h7: begin
                        if(alarm[32 - 1 : 28] >= 4'd2)
                            alarm[32 - 1 : 28] <= 4'd0;
                        else
                            alarm[32 - 1 : 28] <= alarm[32 - 1 : 28] + 1'b1;

                        if((alarm[32 - 1 : 28] == 4'd1) && (alarm[28 - 1 : 24] > 4'd3))
                            alarm[28 - 1 : 24] <= 4'd3;
                    end
                    default: alarm <= 32'h00A00A00;
                endcase
            end
        end
    end
end

endmodule

//alarm_register模块
module alarm_register (
    input clk,
    input rst_n,
    input [2 - 1 : 0] mode,
    input [32 - 1 : 0] data,
    output reg [32 - 1 : 0] alarm_data
);

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)begin
        alarm_data <= 32'hFFFF_FFFF;        // 复位后先给无效值，避免00-00-00立即触发闹钟
    end
    else if(mode == 2'b01)begin
        alarm_data <= data;                 // 闹钟设置模式下保存当前设置值
    end
end

endmodule


//clock_alarm_compare模块（当前时间与闹钟时间进行比较）
module clock_alarm_compare (
    input [2 - 1 :  0]mode,
    input [32 - 1 : 0]clock_input,
    input [32 - 1 : 0]alarm_input,
    output time_up
);

assign time_up = (clock_input == alarm_input) && (mode == 2'b00);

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
    input num_key,               //段选按键
    input pos_key,               //位选按键
    input mode_key,              //模式选择按键--当前按键状态
    input enter_key,             //确认按键
    output [8 - 1 : 0] seg,
    output [8 - 1 : 0] sel,
    output time_up
);

//中间变量
wire en;                    //1ms标志
wire [32 - 1 : 0] clock;    //当前时间（HH-MM-SS）
wire [32 - 1 : 0] alarm;    //闹钟（HH-MM-SS）
reg  [2 - 1 : 0]  mode;     //模式选择    
wire [32 - 1 : 0] alarm_data;   //闹钟寄存器中存储的闹钟
reg  mode_key_d;             //上一次按键状态
wire mode_key_press;         //按键下降沿

assign mode_key_press = mode_key_d && !mode_key;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)begin
        mode <= 2'b0;
        mode_key_d <= 1'b1;
    end
    else begin
        mode_key_d <= mode_key;           //更新上一次状态

        if(mode_key_press) begin
            mode <= mode + 1'b1;
        end
    end
end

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
    .en(en),
    .clk(clk),
    .rst_n(rst_n),
    .num_key(num_key),
    .pos_key(pos_key),
    .enter_key(enter_key),
    .mode(mode),
    .clock(clock)
);

set_alarm u_set_alarm(
    .clk(clk),
    .rst_n(rst_n),
    .num_key(num_key),
    .pos_key(pos_key),
    .mode(mode),
    .alarm(alarm)
);

digit8_digital_tube u_digit8_digital_tube(
    .en(en),
    .clk(clk),
    .rst_n(rst_n),
    .mode(mode),
    .clock_data(clock),
    .alarm_data(alarm),
    .seg(seg),
    .sel(sel)
);

alarm_register u_alarm_register(
    .clk(clk),
    .rst_n(rst_n),
    .mode(mode),
    .data(alarm),
    .alarm_data(alarm_data)
);


clock_alarm_compare u_clock_alarm_compare(
    .clock_input(clock),
    .alarm_input(alarm_data),
    .mode(mode),
    .time_up(time_up)
);


endmodule //Clock
