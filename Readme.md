# Clock_v2 - FPGA 数字时钟（时间设置+闹钟触发）

> EDA 技术大作业 Verilog 模块
> 版本：Clock_v2
> 在 Clock_v1 基础上新增：当前时间设置（`mode=10` + `enter_key`）、闹钟触发输出（`time_up`）

---

## 项目概述

本项目实现了一个完整的数字时钟系统，采用自顶向下的模块化设计思路，主要包含以下功能模块：

- **1ms 延时模块** — 基于系统时钟分频产生 1ms 使能脉冲
- **时钟计数模块** — 实现毫秒→秒→分→时的级联计数与 BCD 转换，支持时间设置
- **闹钟设置模块** — 通过按键设置闹钟时间
- **闹钟寄存器模块** — 保存最终闹钟值
- **闹钟比较模块** — 比较当前时间与闹钟值，输出触发信号
- **八位数码管驱动模块** — 动态扫描驱动 8 位七段数码管显示

## 文件结构

```
Clock_v2/
├── Readme.md                              # 项目说明
├── Clock.srcs/sources_1/new/
│   ├── Clock.v                            # 顶层模块（仅例化和连接）
│   ├── Clock_modules.v                    # 子模块集合（延时、计数、闹钟设置、寄存器、比较器）
│   └── digit8_digital_tube.v              # 八位数码管驱动模块
└── Clock.srcs/sim_1/new/
    └── tb_clock.v                         # Testbench 仿真文件
```

## 模块说明

### 1. `delay_ms` — 1ms 延时模块（位于 Clock_modules.v）
- 输入系统时钟（默认 100MHz），每 1ms 产生一个使能脉冲
- 可配置时钟频率和计数频率

### 2. `Clock_CNT` — 时钟计数模块（位于 Clock_modules.v）
- 秒计数：0 ~ 59，满 60 向分进位
- 分计数：0 ~ 59，满 60 向时进位
- 时计数：0 ~ 23，满 24 归零
- 输出 32 位 BCD 格式数据，格式为 `HH-MM-SS`（`A` 表示分隔符 `-`）
- 支持 `mode=10` 时间设置：`num_key`/`pos_key` 编辑，`enter_key` 确认加载

### 3. `set_alarm` — 闹钟设置模块（位于 Clock_modules.v）
- `mode=01` 时响应按键设置闹钟
- `num_key` 当前位加 1，`pos_key` 切换编辑位置
- 合法范围：秒/分 0~59，时 0~23

### 4. `alarm_register` — 闹钟寄存器模块（位于 Clock_modules.v）
- 复位后输出 `32'hFFFF_FFFF`，避免误触发
- `mode=01` 时锁存闹钟设置值

### 5. `clock_alarm_compare` — 闹钟比较模块（位于 Clock_modules.v）
- 仅在 `mode=00`（正常计时）时，`clock == alarm_data` 输出 `time_up=1`

### 6. `digit8_digital_tube` — 八位数码管驱动模块（位于 digit8_digital_tube.v）
- 内含 8 进制计数器（`CNT_8`）用于循环扫描
- 3-8 译码器（`decoder_3_8`）实现位选
- 段选译码器（`seven_segment_display`）实现数字到段码的转换
- 数据选择器（`select_num`）根据扫描位索引选取对应数据
- 支持 `mode=10` 显示当前时间（校准模式）

### 7. `Clock` — 顶层模块（位于 Clock.v）
- 例化上述所有子模块，完成整体时钟功能
- 内部维护 `mode` 状态机，通过 `mode_key` 按键切换

## 模式说明

| mode | 显示内容 | 功能 |
|------|----------|------|
| `2'b00` | 当前时钟时间 | 正常计时 |
| `2'b01` | 闹钟设置时间 | 设置闹钟 |
| `2'b10` | 当前时间设置 | 校准当前时间 |
| `2'b11` | 默认显示 `00-00-00` | 无功能 |

## 顶层接口

| 接口 | 方向 | 说明 |
|------|------|------|
| `clk` | input | 系统时钟 |
| `rst_n` | input | 低电平有效复位 |
| `num_key` | input | 数字加一按键 |
| `pos_key` | input | 设置位切换按键 |
| `mode_key` | input | 模式切换按键 |
| `enter_key` | input | 确认按键（时间设置确认） |
| `seg` | output | 数码管段选输出 |
| `sel` | output | 数码管位选输出 |
| `time_up` | output | 闹钟触发输出 |

## 仿真说明

Testbench 文件位于 `Clock.srcs/sim_1/new/tb_clock.v`，采用加速参数进行仿真：

| 参数 | 说明 |
|------|------|
| `CLK_PERIOD` | 仿真时钟周期：10ns |
| `CLK_FREQUENCY` | 仿真时钟频率：1000Hz（加速） |
| `CNT_FREQUENCY` | 计数频率：200Hz |
| `MS_PER_SECOND` | 每秒脉冲数：4（加速） |
| `S_MAX / M_MAX / H_MAX` | 秒/分/时最大值：59/59/23 |

仿真流程：
1. 复位后正常计时
2. 设置当前时间为 `20:55:00`（`mode=10` + `enter_key`）
3. 设置闹钟为 `20:55:10`（`mode=01`）
4. 等待 `time_up` 在 `20:55:10` 触发

## 使用方法

1. 在 Vivado 中创建新工程
2. 将 `Clock.srcs/sources_1/new/` 目录下的 3 个源文件添加到 Design Sources
3. 将 `Clock.srcs/sim_1/new/tb_clock.v` 添加到 Simulation Sources
4. 运行行为仿真（Behavioral Simulation）验证功能

## 参数化设计

所有关键参数均可通过顶层模块参数化配置，方便适配不同的 FPGA 平台和显示需求：

- `CLK_frequency` — 系统时钟频率
- `CNT_frequency` — 计数频率
- `S_MAX` / `M_MAX` / `H_MAX` — 秒/分/时最大值
- `MS_PER_SECOND` — 每秒包含的脉冲数

## 版本信息

- **版本**: v2
- **开发工具**: Vivado
- **语言**: Verilog HDL
- **日期**: 2026-06-09
