# Clock_v1 - FPGA 数字时钟

基于 Verilog HDL 的 FPGA 数字时钟设计，支持 **时:分:秒** 的八位数码管实时显示。

## 项目概述

本项目实现了一个完整的数字时钟系统，采用自顶向下的模块化设计思路，主要包含以下功能模块：

- **1ms 延时模块** — 基于系统时钟分频产生 1ms 使能脉冲
- **时钟计数模块** — 实现毫秒→秒→分→时的级联计数与 BCD 转换
- **八位数码管驱动模块** — 动态扫描驱动 8 位七段数码管显示

## 目录结构

```
Clock_v1/
├── README.md                 # 项目说明
├── src/
│   ├── Clock.v               # 顶层模块 + 延时模块 + 时钟计数模块
│   └── digit8_digital_tube.v # 八位数码管驱动模块
└── sim/
    └── tb_clock.v            # Testbench 仿真文件
```

## 模块说明

### 1. `delay_ms` — 1ms 延时模块
- 输入系统时钟（默认 100MHz），每 1ms 产生一个使能脉冲
- 可配置时钟频率和计数频率

### 2. `Clock_CNT` — 时钟计数模块
- 秒计数：0 ~ 59，满 60 向分进位
- 分计数：0 ~ 59，满 60 向时进位
- 时计数：0 ~ 23，满 24 归零
- 输出 32 位 BCD 格式数据，格式为 `HH-MM-SS`（`F` 表示分隔符 `-`）

### 3. `digit8_digital_tube` — 八位数码管驱动模块
- 内含 8 进制计数器（`CNT_8`）用于循环扫描
- 3-8 译码器（`decoder_3_8`）实现位选
- 段选译码器（`seven_segment_display`）实现数字到段码的转换
- 数据选择器（`select_num`）根据扫描位索引选取对应数据

### 4. `Clock` — 顶层模块
- 例化上述所有子模块，完成整体时钟功能

## 仿真说明

Testbench 文件位于 `sim/tb_clock.v`，采用加速参数进行仿真：

| 参数 | 说明 |
|------|------|
| `CLK_PERIOD` | 仿真时钟周期：10ns |
| `CLK_FREQUENCY` | 仿真时钟频率：1000Hz（加速） |
| `CNT_FREQUENCY` | 计数频率：200Hz |
| `MS_PER_SECOND` | 每秒脉冲数：1000 |
| `S_MAX / M_MAX / H_MAX` | 秒/分/时最大值（仿真用 60/60/24） |

仿真会监视 `clock` 信号变化，实时显示时、分、秒信息。

## 使用方法

1. 在 Vivado 中创建新工程
2. 将 `src/` 目录下的源文件添加到 Design Sources
3. 将 `sim/` 目录下的 tb 文件添加到 Simulation Sources
4. 运行行为仿真（Behavioral Simulation）验证功能

## 参数化设计

所有关键参数均可通过顶层模块参数化配置，方便适配不同的 FPGA 平板和显示需求：

- `CLK_frequency` — 系统时钟频率
- `CNT_frequency` — 计数频率
- `S_MAX` / `M_MAX` / `H_MAX` — 秒/分/时最大值
- `MS_PER_SECOND` — 每秒包含的脉冲数

## 版本信息

- **版本**: v1
- **开发工具**: Vivado
- **语言**: Verilog HDL
- **日期**: 2026-06-09
