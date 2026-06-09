`timescale 1ns / 1ps

// ============================================================================
// 文件名：Clock_modules.v
// 功能：  包含时钟系统的所有子模块
// 模块清单：
//   1. delay_ms           -- 1ms延时模块，产生周期性使能脉冲
//   2. Clock_CNT          -- 时钟计数模块，负责时/分/秒计时与时间设置
//   3. set_alarm          -- 闹钟设置模块，通过按键设置闹钟时间
//   4. alarm_register     -- 闹钟寄存器模块，保存最终闹钟值
//   5. clock_alarm_compare -- 闹钟比较模块，比较当前时间与闹钟值
// ============================================================================


// ============================================================================
// 模块1：1ms延时模块 delay_ms
// 功能：根据系统时钟频率，周期性产生一个时钟周期的使能脉冲 en
//       en 脉冲频率 = CNT_frequency（默认1000Hz，即1ms一次）
//       该脉冲作为时钟计数和数码管扫描的基础节拍
//
// 参数：
//   CLK_frequency -- 系统时钟频率，默认100MHz
//   CNT_frequency -- 目标使能脉冲频率，默认1000Hz（1ms）
//
// 端口：
//   clk    -- 系统时钟输入
//   rst_n  -- 低电平有效复位
//   en     -- 使能脉冲输出，每 (CLK_frequency/CNT_frequency) 个时钟周期产生一个高脉冲
// ============================================================================
module delay_ms #(
    parameter CLK_frequency = 100_000_000,          // 系统时钟频率--100MHz
    parameter CNT_frequency = 1000                  // 目标计数频率--1000Hz（1ms周期）
)(
    input clk,
    input rst_n,
    output reg en
);

// 分频系数：计数器最大值 = 时钟频率/目标频率 - 1
parameter MAX_CNT = CLK_frequency / CNT_frequency - 1;

// 分频计数器
reg [27 - 1 : 0] cnt;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        en  <= 1'b0;
        cnt <= 0;
    end
    else if(cnt >= MAX_CNT) begin   // 计数达到最大值，产生使能脉冲
        cnt <= 0;
        en  <= 1'b1;
    end
    else begin
        cnt <= cnt + 1'b1;
        en  <= 1'b0;
    end
end

endmodule


// ============================================================================
// 模块2：时钟计数模块 Clock_CNT
// 功能：实现时/分/秒的计时逻辑，并支持通过按键设置当前时间
//
// 工作模式（由 mode 信号控制）：
//   mode=2'b00 -- 正常计时模式：根据 en 脉冲自动递增时间
//   mode=2'b10 -- 时间设置模式：通过 num_key/pos_key/enter_key 设置时间
//
// 时间格式：32位 BCD 编码 "HH-MM-SS"
//   [31:28] 时十位 | [27:24] 时个位 | [23:20] 分隔符'-' | [19:16] 分十位
//   [15:12] 分个位 | [11:8]  分隔符'-' | [7:4]   秒十位  | [3:0]   秒个位
//
// 参数：
//   S_MAX          -- 秒最大值，默认59
//   M_MAX          -- 分最大值，默认59
//   H_MAX          -- 时最大值，默认23
//   MS_PER_SECOND  -- 每秒包含的使能脉冲数，默认1000
//
// 端口：
//   clk       -- 系统时钟
//   rst_n     -- 低电平有效复位
//   en        -- 使能脉冲输入（来自 delay_ms）
//   mode      -- 工作模式（2位）
//   pos_key   -- 选位按键（时间设置模式下切换编辑位置）
//   num_key   -- 数字按键（时间设置模式下当前位加1）
//   enter_key -- 确认按键（时间设置模式下确认并加载时间）
//   clock     -- 32位时间输出（BCD格式 HH-MM-SS）
// ============================================================================
module Clock_CNT #(
    parameter S_MAX = 59,               // 秒计数最大值：默认0~59
    parameter M_MAX = 59,               // 分计数最大值：默认0~59
    parameter H_MAX = 23,               // 时计数最大值：默认0~23
    parameter MS_PER_SECOND = 1000      // 1秒包含的使能脉冲数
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

// --------------- 内部二进制计数器 ---------------
reg [6-1:0] h_bin;      // 时（二进制，0~23）
reg [6-1:0] m_bin;      // 分（二进制，0~59）
reg [6-1:0] s_bin;      // 秒（二进制，0~59）

// --------------- 时间设置相关寄存器 ---------------
reg [32 - 1 : 0] time_temp;    // 时间暂存BCD（编辑缓冲区）
reg [3 - 1 : 0] pos;           // 当前编辑位置（0~7对应8个显示位）
reg num_key_d;                  // num_key 上一拍状态
reg pos_key_d;                  // pos_key 上一拍状态
reg enter_key_d;                // enter_key 上一拍状态

// 按键下降沿检测信号
wire num_key_press;
wire pos_key_press;
wire enter_key_press;

assign num_key_press  = num_key_d  && !num_key;
assign pos_key_press  = pos_key_d  && !pos_key;
assign enter_key_press = enter_key_d && !enter_key;

// --------------- 毫秒计数器 ---------------
reg [16-1:0] cnt_ms;    // 毫秒计数器

// 计数器标志变量
wire add_cnt_ms;        // 毫秒计数器递增条件
wire add_s;             // 秒计数器递增条件
wire add_m;             // 分计数器递增条件
wire add_h;             // 时计数器递增条件

// 计数器结束标志
wire end_cnt_ms;        // 毫秒计数器溢出（1秒到）
wire end_s;             // 秒计数器溢出
wire end_m;             // 分计数器溢出
wire end_h;             // 时计数器溢出

// BCD 显示用的十位和个位
reg [4-1:0] h_tens;     // 时 十位
reg [4-1:0] h_ones;     // 时 个位
reg [4-1:0] m_tens;     // 分 十位
reg [4-1:0] m_ones;     // 分 个位
reg [4-1:0] s_tens;     // 秒 十位
reg [4-1:0] s_ones;     // 秒 个位


// --------------- 毫秒计数器逻辑 ---------------
// 功能：收到 MS_PER_SECOND 个使能脉冲后产生1秒进位
// 仅在 mode=00（正常计时）时工作
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        cnt_ms <= 0;
    else if(end_cnt_ms)
        cnt_ms <= 0;
    else if(add_cnt_ms)
        cnt_ms <= cnt_ms + 1'b1;
end

assign add_cnt_ms = (en == 1'b1) && (mode == 2'b00);
assign end_cnt_ms = add_cnt_ms && (cnt_ms >= MS_PER_SECOND - 1);


// --------------- 秒计数器逻辑 (0~S_MAX) ---------------
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        s_bin <= 0;
    else if(end_s)
        s_bin <= 0;
    else if(add_s)
        s_bin <= s_bin + 1'b1;
end

assign add_s = end_cnt_ms && (mode == 2'b00);
assign end_s = (s_bin >= S_MAX) && add_s;


// --------------- 分计数器逻辑 (0~M_MAX) ---------------
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        m_bin <= 0;
    else if(end_m)
        m_bin <= 0;
    else if(add_m)
        m_bin <= m_bin + 1'b1;
end

assign add_m = end_s && (mode == 2'b00);
assign end_m = (m_bin >= M_MAX) && add_m;


// --------------- 时计数器逻辑 (0~H_MAX) ---------------
always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        h_bin <= 0;
    else if(end_h)
        h_bin <= 0;
    else if(add_h)
        h_bin <= h_bin + 1'b1;
end

assign add_h = end_m && (mode == 2'b00);
assign end_h = (h_bin >= H_MAX) && add_h;


// --------------- 时间设置逻辑 (mode=2'b10) ---------------
// 功能：在时间设置模式下，通过按键编辑 time_temp 暂存区
//       pos_key 切换编辑位置（0~7循环）
//       num_key 当前位加1（带合法范围限制）
//       enter_key 确认：将 BCD 转为二进制加载到 h_bin/m_bin/s_bin
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        pos        <= 0;
        num_key_d  <= 1'b1;
        pos_key_d  <= 1'b1;
        enter_key_d <= 1'b1;
        time_temp  <= 32'h00A00A00;
    end
    else begin
        // 更新按键上一拍状态（用于下降沿检测）
        num_key_d   <= num_key;
        pos_key_d   <= pos_key;
        enter_key_d <= enter_key;

        if(mode == 2'b10) begin                 // 时间设置模式
            if(pos_key_press) begin
                pos <= pos + 1'b1;              // 切换编辑位置
            end
            else if(num_key_press) begin
                case(pos)
                    // pos=0: 秒个位（0~9循环）
                    3'h0: begin
                        if(time_temp[4 - 1 : 0] >= 4'd9)
                            time_temp[4 - 1 : 0] <= 4'd0;
                        else
                            time_temp[4 - 1 : 0] <= time_temp[4 - 1 : 0] + 1'b1;
                    end
                    // pos=1: 秒十位（0~5循环）
                    3'h1: begin
                        if(time_temp[8 - 1 : 4] >= 4'd5)
                            time_temp[8 - 1 : 4] <= 4'd0;
                        else
                            time_temp[8 - 1 : 4] <= time_temp[8 - 1 : 4] + 1'b1;
                    end
                    // pos=2: 分隔符'-'（不可编辑）
                    3'h2: time_temp[12 - 1 : 8] <= 4'hA;
                    // pos=3: 分个位（0~9循环）
                    3'h3: begin
                        if(time_temp[16 - 1 : 12] >= 4'd9)
                            time_temp[16 - 1 : 12] <= 4'd0;
                        else
                            time_temp[16 - 1 : 12] <= time_temp[16 - 1 : 12] + 1'b1;
                    end
                    // pos=4: 分十位（0~5循环）
                    3'h4: begin
                        if(time_temp[20 - 1 : 16] >= 4'd5)
                            time_temp[20 - 1 : 16] <= 4'd0;
                        else
                            time_temp[20 - 1 : 16] <= time_temp[20 - 1 : 16] + 1'b1;
                    end
                    // pos=5: 分隔符'-'（不可编辑）
                    3'h5: time_temp[24 - 1 : 20] <= 4'hA;
                    // pos=6: 时个位（0~9，但需配合十位限制为0~23）
                    3'h6: begin
                        if((time_temp[32 - 1 : 28] >= 4'd2) && (time_temp[28 - 1 : 24] >= 4'd3))
                            time_temp[28 - 1 : 24] <= 4'd0;
                        else if(time_temp[28 - 1 : 24] >= 4'd9)
                            time_temp[28 - 1 : 24] <= 4'd0;
                        else
                            time_temp[28 - 1 : 24] <= time_temp[28 - 1 : 24] + 1'b1;
                    end
                    // pos=7: 时十位（0~2循环，配合个位限制为0~23）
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
                // 确认设置：BCD转二进制，加载到计数器，清零毫秒
                s_bin  <= time_temp[7:4] * 4'd10 + time_temp[3:0];
                m_bin  <= time_temp[19:16] * 4'd10 + time_temp[15:12];
                h_bin  <= time_temp[31:28] * 4'd10 + time_temp[27:24];
                cnt_ms <= 0;
            end
        end
    end
end


// --------------- 组合输出：二进制转BCD ---------------
// 功能：将 h_bin/m_bin/s_bin 转换为 32位 BCD 格式输出
always @(*) begin
    s_tens = s_bin / 10;
    s_ones = s_bin % 10;
    m_tens = m_bin / 10;
    m_ones = m_bin % 10;
    h_tens = h_bin / 10;
    h_ones = h_bin % 10;

    clock[32 - 1 : 28] = h_tens;   // 时十位
    clock[28 - 1 : 24] = h_ones;   // 时个位
    clock[24 - 1 : 20] = 4'hA;     // 分隔符 '-'
    clock[20 - 1 : 16] = m_tens;   // 分十位
    clock[16 - 1 : 12] = m_ones;   // 分个位
    clock[12 - 1 : 8]  = 4'hA;     // 分隔符 '-'
    clock[8 - 1 : 4]   = s_tens;   // 秒十位
    clock[4 - 1 : 0]   = s_ones;   // 秒个位
end

endmodule


// ============================================================================
// 模块3：闹钟设置模块 set_alarm
// 功能：在 mode=2'b01（闹钟设置模式）下，通过按键设置闹钟时间
//       pos_key 切换编辑位置（0~7循环）
//       num_key 当前位加1（带合法范围限制）
//
// 端口：
//   clk     -- 系统时钟
//   rst_n   -- 低电平有效复位
//   num_key -- 数字按键
//   pos_key -- 选位按键
//   mode    -- 工作模式（2位）
//   alarm   -- 32位闹钟时间输出（BCD格式 HH-MM-SS）
// ============================================================================
module set_alarm (
    input clk,
    input rst_n,
    input num_key,
    input pos_key,
    input [2 - 1 : 0] mode,
    output reg [32 - 1 : 0] alarm
);

reg [3 - 1 : 0] pos;       // 当前编辑位置
reg num_key_d;              // num_key 上一拍状态
reg pos_key_d;              // pos_key 上一拍状态

wire num_key_press;
wire pos_key_press;

assign num_key_press = num_key_d && !num_key;
assign pos_key_press = pos_key_d && !pos_key;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        pos       <= 0;
        num_key_d <= 1'b1;
        pos_key_d <= 1'b1;
        alarm     <= 32'h00A00A00;
    end
    else begin
        num_key_d <= num_key;
        pos_key_d <= pos_key;

        if(mode == 2'b01) begin                 // 仅在闹钟设置模式下响应
            if(pos_key_press) begin
                pos <= pos + 1'b1;              // 切换编辑位置
            end
            else if(num_key_press) begin
                case(pos)
                    // pos=0: 秒个位（0~9循环）
                    3'h0: begin
                        if(alarm[4 - 1 : 0] >= 4'd9)
                            alarm[4 - 1 : 0] <= 4'd0;
                        else
                            alarm[4 - 1 : 0] <= alarm[4 - 1 : 0] + 1'b1;
                    end
                    // pos=1: 秒十位（0~5循环）
                    3'h1: begin
                        if(alarm[8 - 1 : 4] >= 4'd5)
                            alarm[8 - 1 : 4] <= 4'd0;
                        else
                            alarm[8 - 1 : 4] <= alarm[8 - 1 : 4] + 1'b1;
                    end
                    // pos=2: 分隔符'-'（不可编辑）
                    3'h2: alarm[12 - 1 : 8] <= 4'hA;
                    // pos=3: 分个位（0~9循环）
                    3'h3: begin
                        if(alarm[16 - 1 : 12] >= 4'd9)
                            alarm[16 - 1 : 12] <= 4'd0;
                        else
                            alarm[16 - 1 : 12] <= alarm[16 - 1 : 12] + 1'b1;
                    end
                    // pos=4: 分十位（0~5循环）
                    3'h4: begin
                        if(alarm[20 - 1 : 16] >= 4'd5)
                            alarm[20 - 1 : 16] <= 4'd0;
                        else
                            alarm[20 - 1 : 16] <= alarm[20 - 1 : 16] + 1'b1;
                    end
                    // pos=5: 分隔符'-'（不可编辑）
                    3'h5: alarm[24 - 1 : 20] <= 4'hA;
                    // pos=6: 时个位（0~9，配合十位限制为0~23）
                    3'h6: begin
                        if((alarm[32 - 1 : 28] >= 4'd2) && (alarm[28 - 1 : 24] >= 4'd3))
                            alarm[28 - 1 : 24] <= 4'd0;
                        else if(alarm[28 - 1 : 24] >= 4'd9)
                            alarm[28 - 1 : 24] <= 4'd0;
                        else
                            alarm[28 - 1 : 24] <= alarm[28 - 1 : 24] + 1'b1;
                    end
                    // pos=7: 时十位（0~2循环，配合个位限制为0~23）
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


// ============================================================================
// 模块4：闹钟寄存器模块 alarm_register
// 功能：保存最终闹钟设置值
//       复位后输出 32'hFFFF_FFFF（无效值），避免 00-00-00 误触发闹钟
//       在 mode=2'b01 时，将 set_alarm 输出的 alarm 值锁存到 alarm_data
//       离开闹钟设置模式后，alarm_data 保持最后一次设置的值
//
// 端口：
//   clk        -- 系统时钟
//   rst_n      -- 低电平有效复位
//   mode       -- 工作模式（2位）
//   data       -- 32位数据输入（来自 set_alarm 的 alarm 输出）
//   alarm_data -- 32位闹钟数据输出（寄存器保存值）
// ============================================================================
module alarm_register (
    input clk,
    input rst_n,
    input [2 - 1 : 0] mode,
    input [32 - 1 : 0] data,
    output reg [32 - 1 : 0] alarm_data
);

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
        alarm_data <= 32'hFFFF_FFFF;        // 复位后给无效值，避免误触发
    else if(mode == 2'b01)
        alarm_data <= data;                 // 闹钟设置模式下锁存当前值
end

endmodule


// ============================================================================
// 模块5：闹钟比较模块 clock_alarm_compare
// 功能：比较当前时间 clock_input 与闹钟值 alarm_input
//       仅在 mode=2'b00（正常计时模式）下，相等时输出 time_up=1
//       其它模式下 time_up 强制为 0，避免设置时间/闹钟时误触发
//
// 端口：
//   mode        -- 工作模式（2位）
//   clock_input -- 32位当前时间输入（BCD格式）
//   alarm_input -- 32位闹钟值输入（BCD格式）
//   time_up     -- 闹钟触发输出（1=触发，0=未触发）
// ============================================================================
module clock_alarm_compare (
    input [2 - 1 : 0] mode,
    input [32 - 1 : 0] clock_input,
    input [32 - 1 : 0] alarm_input,
    output time_up
);

assign time_up = (clock_input == alarm_input) && (mode == 2'b00);

endmodule
