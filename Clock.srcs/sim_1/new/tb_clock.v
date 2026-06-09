`timescale 1ns / 1ps

module tb_clock();

// 仿真加速参数：10ns周期、每5个时钟产生1个"1ms"使能、每4个"1ms"进1秒
parameter CLK_PERIOD       = 10;
parameter CLK_FREQUENCY    = 1000;
parameter CNT_FREQUENCY    = 200;
parameter MS_PER_SECOND    = 4;
parameter S_MAX            = 59;
parameter M_MAX            = 59;
parameter H_MAX            = 23;

//复位信号持续时间
parameter RST_TIME = 3;

reg clk;
reg rst_n;
reg num_key;
reg pos_key;
reg mode_key;
reg enter_key;
wire [7:0] seg;
wire [7:0] sel;
wire time_up;
reg time_up_seen;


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
    .num_key(num_key),
    .pos_key(pos_key),
    .mode_key(mode_key),
    .enter_key(enter_key),
    .seg(seg),
    .sel(sel),
    .time_up(time_up)
);

initial begin
    clk = 1'b0;
    forever #(CLK_PERIOD/2) clk = ~clk;
end

task press_num_key;
begin
    @(negedge clk);
    num_key = 1'b0;
    @(negedge clk);
    num_key = 1'b1;
end
endtask

task press_pos_key;
begin
    @(negedge clk);
    pos_key = 1'b0;
    @(negedge clk);
    pos_key = 1'b1;
end
endtask

task press_mode_key;
begin
    @(negedge clk);
    mode_key = 1'b0;
    @(negedge clk);
    mode_key = 1'b1;
end
endtask

task press_enter_key;
begin
    @(negedge clk);
    enter_key = 1'b0;
    @(negedge clk);
    enter_key = 1'b1;
end
endtask

initial begin
    rst_n = 0;
    num_key = 1'b1;
    pos_key = 1'b1;
    mode_key = 1'b1;
    enter_key = 1'b1;
    time_up_seen = 1'b0;
    #(RST_TIME * CLK_PERIOD);
    rst_n = 1;

    // ========================
    // 第1阶段：正常计时（mode=00）
    // ========================
    #1000;

    // ========================
    // 第2阶段：设置当前时间（mode=10）
    // 按两次mode_key: 00->01->10
    // ========================
    press_mode_key();
    press_mode_key();

    // 设置时间为 20:55:00
    // 按顺序经过各位置：
    // pos=0(s个) pos=1(s十) pos=2(-) pos=3(m个) pos=4(m十) pos=5(-) pos=6(h个) pos=7(h十)
    // 需要设置: pos=3(m个=5), pos=4(m十=5), pos=7(h十=2)

    // 移到pos=3(分个位): 按3次pos_key
    repeat(3) press_pos_key();  // 0->1->2->3
    repeat(5) press_num_key();  // m_ones=5

    // 移到pos=4(分十位): 按1次pos_key
    press_pos_key();            // 3->4
    repeat(5) press_num_key();  // m_tens=5

    // 移到pos=7(时十位): 按3次pos_key
    repeat(3) press_pos_key();  // 4->5->6->7
    repeat(2) press_num_key();  // h_tens=2

    // 确认时间设置
    press_enter_key();

    // 切回正常显示模式：10->11->00，按两次mode_key
    press_mode_key();
    press_mode_key();

    // 观察从20:55:00开始计时
    #2000;

    // ========================
    // 第3阶段：设置闹钟（mode=01）
    // 按一次mode_key: 00->01
    // ========================
    press_mode_key();

    // 设置闹钟为 20:55:10
    // 按顺序经过各位置：
    // pos=0(s个) pos=1(s十) pos=2(-) pos=3(m个) pos=4(m十) pos=5(-) pos=6(h个) pos=7(h十)
    // 需要设置: pos=1(s十=1), pos=3(m个=5), pos=4(m十=5), pos=7(h十=2)

    // 移到pos=1(秒十位): 按1次pos_key
    press_pos_key();            // 0->1
    repeat(1) press_num_key();  // s_tens=1

    // 移到pos=3(分个位): 按2次pos_key
    repeat(2) press_pos_key();  // 1->2->3
    repeat(5) press_num_key();  // m_ones=5

    // 移到pos=4(分十位): 按1次pos_key
    press_pos_key();            // 3->4
    repeat(5) press_num_key();  // m_tens=5

    // 移到pos=7(时十位): 按3次pos_key
    repeat(3) press_pos_key();  // 4->5->6->7
    repeat(2) press_num_key();  // h_tens=2

    //等待一段时间，观察此时数码管状态
    #2000
    // 切回正常显示：01->10->11->00，按三次mode_key
    press_mode_key();
    press_mode_key();
    press_mode_key();

    // 等待闹钟触发（从55:00到55:10，需要10秒 = 10*200ns = 2000ns，留余量）
    #5000;

    if(!time_up_seen) begin
        $display("ERROR: time_up was not asserted when clock reached alarm_data.");
        $stop;
    end
    else begin
        $display("PASS: time_up asserted when clock matched alarm_data.");
    end
    $finish;
end

// 监视 clock 信号变化
always @(posedge clk) begin
    if (uut_clock.en) begin
        $display("T=%0t | mode=%b | H=%0d M=%0d S=%0d | clock=%h | alarm=%h | alarm_data=%h | time_up=%b | sel=%b seg=%b",
                 $time,
                 uut_clock.mode,
                 uut_clock.u_Clock_CNT.h_bin,
                 uut_clock.u_Clock_CNT.m_bin,
                 uut_clock.u_Clock_CNT.s_bin,
                 uut_clock.clock,
                 uut_clock.alarm,
                 uut_clock.alarm_data,
                 time_up,
                 sel,
                 seg);
        if(time_up) begin
            time_up_seen = 1'b1;
            $display("ALARM HIT: clock=%h alarm_data=%h time_up=%b", uut_clock.clock, uut_clock.alarm_data, time_up);
        end
    end
end

endmodule
