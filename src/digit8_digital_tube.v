`timescale 1ns / 1ps

//8进制计数器---用于循环扫描8位数码管
module CNT_8 (
    input clk,
    input rst_n,
    input en,
    output reg [3 - 1 : 0] num
);

always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        num <= 0;
    end
    else if(en == 1'b1) begin
        num <= num + 1'b1;
    end
end

endmodule

//3-8译码器模块----处理七段数码管的位选----低电平有效
module decoder_3_8 (
    input wire [3 - 1 : 0] Ain,
    output reg [8 - 1 : 0] sel
);

always @(*) begin
    case(Ain)
        3'h0: sel = 8'b1111_1110; // 0
        3'h1: sel = 8'b1111_1101; // 1
        3'h2: sel = 8'b1111_1011; // 2
        3'h3: sel = 8'b1111_0111; // 3
        3'h4: sel = 8'b1110_1111; // 4
        3'h5: sel = 8'b1101_1111; // 5
        3'h6: sel = 8'b1011_1111; // 6
        3'h7: sel = 8'b0111_1111; // 7
        default: sel = 8'b1111_1111; // 全灭
    endcase
end

endmodule //decoder_3_8


//七段数码管段选模块
module seven_segment_display (
    input  wire [3:0] bin,
    output reg  [7:0] seg
);

always @(*) begin
    case(bin)
        4'h0: seg = 8'b0000_0011; // 0
        4'h1: seg = 8'b1001_1111; // 1
        4'h2: seg = 8'b0010_0101; // 2
        4'h3: seg = 8'b0000_1101; // 3
        4'h4: seg = 8'b1001_1001; // 4
        4'h5: seg = 8'b0100_1001; // 5
        4'h6: seg = 8'b0100_0001; // 6
        4'h7: seg = 8'b0001_1111; // 7
        4'h8: seg = 8'b0000_0001; // 8
        4'h9: seg = 8'b0000_1001; // 9
        4'hF: seg = 8'b1110_0001; // -    输入‘F’显示‘-’
        default: seg = 8'b1111_1111; // 全灭
    endcase
end

endmodule


//根据位选索引选择对应数字的模块
module select_num (
    input wire [3 - 1 : 0] sel,
    input wire [32 - 1 : 0] data,
    output reg [4 - 1 : 0] num
);

always @(*) begin
    case(sel)
        3'h0: num = data[4 - 1 : 0];   // 第1位：秒个位
        3'h1: num = data[8 - 1 : 4];   // 第2位：秒十位
        3'h2: num = data[12 - 1 : 8];  // 第3位：-
        3'h3: num = data[16 - 1 : 12]; // 第4位：分个位
        3'h4: num = data[20 - 1 : 16]; // 第5位：分十位
        3'h5: num = data[24 - 1 : 20]; // 第6位：-
        3'h6: num = data[28 - 1 : 24]; // 第7位：时个位
        3'h7: num = data[32 - 1 : 28]; // 第8位：时十位
        default: num = 4'hF;
    endcase
end

endmodule


//最终的顶层模块---8路数码管显示
module digit8_digital_tube (
    input en,
    input clk,
    input rst_n,
    input [32 - 1 : 0] data,
    output [8 - 1 : 0] seg,
    output [8 - 1 : 0] sel
);

//顶层模块中间变量
wire [3 - 1 : 0] num;
wire [4 - 1 : 0] data_in;

CNT_8 u_cnt_8(
    .clk(clk),
    .rst_n(rst_n),
    .en(en),
    .num(num)
);

decoder_3_8 u_decoder_3_8(
    .Ain(num),
    .sel(sel)
);

select_num u_select_num(
    .sel(num),
    .data(data),
    .num(data_in)
);

seven_segment_display u_seven_segment_display(
    .bin(data_in),
    .seg(seg)
);

endmodule //digit8_digital_tube
