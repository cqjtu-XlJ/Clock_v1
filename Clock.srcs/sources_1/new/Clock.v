`timescale 1ns / 1ps

// ============================================================================
// 文件名：Clock.v
// 功能：  顶层时钟模块
//         例化并连接所有子模块，实现数码管时钟+闹钟+时间设置的完整功能
//
// 子模块清单：
//   1. delay_ms            -- 1ms延时模块（来自 Clock_modules.v）
//   2. Clock_CNT           -- 时钟计数模块（来自 Clock_modules.v）
//   3. set_alarm           -- 闹钟设置模块（来自 Clock_modules.v）
//   4. digit8_digital_tube -- 数码管驱动模块（来自 digit8_digital_tube.v）
//   5. alarm_register      -- 闹钟寄存器模块（来自 Clock_modules.v）
//   6. clock_alarm_compare -- 闹钟比较模块（来自 Clock_modules.v）
//
// 顶层接口：
//   clk       -- 系统时钟
//   rst_n     -- 低电平有效复位
//   num_key   -- 数字加一按键
//   pos_key   -- 选位切换按键
//   mode_key  -- 模式切换按键
//   enter_key -- 确认按键（时间设置确认）
//   seg       -- 数码管段选输出（8位，低电平有效）
//   sel       -- 数码管位选输出（8位，低电平有效）
//   time_up   -- 闹钟触发输出（1=闹钟响，0=正常）
//
// 模式说明：
//   mode=2'b00 -- 正常计时模式，显示当前时间
//   mode=2'b01 -- 闹钟设置模式，显示并编辑闹钟时间
//   mode=2'b10 -- 时间设置模式，显示并编辑当前时间
//   mode=2'b11 -- 默认模式，显示 00-00-00
//
// 按键操作流程：
//   1. 上电后默认 mode=00，正常计时
//   2. 按 mode_key 切换模式：00->01->10->11->00 循环
//   3. 在 mode=01 下：pos_key 选位，num_key 设置闹钟
//   4. 在 mode=10 下：pos_key 选位，num_key 设置时间，enter_key 确认
//   5. 当前时间等于闹钟值且 mode=00 时，time_up 拉高
// ============================================================================

module Clock #(
    parameter CLK_frequency = 100_000_000,      // 系统时钟频率
    parameter CNT_frequency = 1000,             // 使能脉冲频率
    parameter S_MAX = 59,                       // 秒最大值
    parameter M_MAX = 59,                       // 分最大值
    parameter H_MAX = 23,                       // 时最大值
    parameter MS_PER_SECOND = 1000              // 每秒使能脉冲数
)(
    input clk,                      // 系统时钟
    input rst_n,                    // 低电平有效复位
    input num_key,                  // 数字加一按键
    input pos_key,                  // 选位切换按键
    input mode_key,                 // 模式切换按键
    input enter_key,                // 确认按键
    output [8 - 1 : 0] seg,        // 数码管段选
    output [8 - 1 : 0] sel,        // 数码管位选
    output time_up                  // 闹钟触发信号
);

// --------------- 中间信号 ---------------
wire en;                            // 1ms使能脉冲
wire [32 - 1 : 0] clock;           // 当前时间（BCD: HH-MM-SS）
wire [32 - 1 : 0] alarm;           // 闹钟设置值（BCD: HH-MM-SS）
wire [32 - 1 : 0] alarm_data;      // 闹钟寄存器保存值
reg  [2 - 1 : 0]  mode;            // 当前工作模式

// --------------- 模式切换逻辑 ---------------
// 功能：检测 mode_key 下降沿，每按一次 mode 加 1
//       mode 循环：00 -> 01 -> 10 -> 11 -> 00
reg  mode_key_d;                    // mode_key 上一拍状态
wire mode_key_press;                // mode_key 下降沿

assign mode_key_press = mode_key_d && !mode_key;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        mode       <= 2'b0;
        mode_key_d <= 1'b1;
    end
    else begin
        mode_key_d <= mode_key;
        if(mode_key_press)
            mode <= mode + 1'b1;
    end
end

// --------------- 子模块例化 ---------------

// 1. 1ms延时模块：产生周期性使能脉冲
delay_ms #(
    .CLK_frequency(CLK_frequency),
    .CNT_frequency(CNT_frequency)
) u_delay_ms(
    .clk(clk),
    .rst_n(rst_n),
    .en(en)
);

// 2. 时钟计数模块：时/分/秒计时 + 时间设置
Clock_CNT #(
    .S_MAX(S_MAX),
    .M_MAX(M_MAX),
    .H_MAX(H_MAX),
    .MS_PER_SECOND(MS_PER_SECOND)
) u_Clock_CNT(
    .clk(clk),
    .rst_n(rst_n),
    .en(en),
    .mode(mode),
    .num_key(num_key),
    .pos_key(pos_key),
    .enter_key(enter_key),
    .clock(clock)
);

// 3. 闹钟设置模块：通过按键编辑闹钟时间
set_alarm u_set_alarm(
    .clk(clk),
    .rst_n(rst_n),
    .num_key(num_key),
    .pos_key(pos_key),
    .mode(mode),
    .alarm(alarm)
);

// 4. 数码管驱动模块：动态扫描8位数码管
digit8_digital_tube u_digit8_digital_tube(
    .clk(clk),
    .rst_n(rst_n),
    .en(en),
    .mode(mode),
    .clock_data(clock),
    .alarm_data(alarm),
    .seg(seg),
    .sel(sel)
);

// 5. 闹钟寄存器模块：保存最终闹钟值
alarm_register u_alarm_register(
    .clk(clk),
    .rst_n(rst_n),
    .mode(mode),
    .data(alarm),
    .alarm_data(alarm_data)
);

// 6. 闹钟比较模块：当前时间 == 闹钟值时触发
clock_alarm_compare u_clock_alarm_compare(
    .mode(mode),
    .clock_input(clock),
    .alarm_input(alarm_data),
    .time_up(time_up)
);

endmodule //Clock
