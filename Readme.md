# Clock_v2 — 数码管计时+闹钟+时间设置

> EDA 技术大作业 Verilog 模块  
> 版本：Clock_v2  
> 在 Clock_v1 基础上新增：当前时间设置（`mode=10` + `enter_key`）、闹钟触发输出（`time_up`）

---

## 数码管计时+闹钟功能模块逻辑核查 & Testbench 编写需求整理

## 一、现有模块说明

已完成基础功能模块与顶层模块设计，模块清单如下：

1. **八位数码管驱动模块 `digit8_digital_tube`**  
   负责8位数码管的动态扫描、段码输出与位选输出。

2. **1ms延时模块 `delay_ms`**  
   根据输入系统时钟产生周期性的 `en` 使能脉冲，作为计时与数码管扫描的基础节拍。

3. **时钟逻辑模块 `Clock_CNT`**  
   实现时、分、秒计时逻辑，并将二进制时间转换为八位数码管显示数据，显示格式为：

   ```text
   HH-MM-SS
   ```

   同时支持通过 `mode=2'b10` 设置当前时间：
   - 在 `mode=2'b10` 时，使用 `num_key`/`pos_key` 编辑时间暂存寄存器 `time_temp`
   - 按下 `enter_key` 后，将 `time_temp` 的 BCD 值转换为二进制并加载到 `h_bin`/`m_bin`/`s_bin`，同时清零 `cnt_ms`
   - 之后从设定的时间继续正常计时

4. **闹钟设置模块 `set_alarm`**  
   通过 `num_key` 和 `pos_key` 设置闹钟时间。

   - `num_key`：当前选中位数字加 1
   - `pos_key`：切换当前设置位
   - 仅在 `mode = 2'b01` 时响应设置按键
   - 支持秒、分、时各位的合法范围限制
   - 输出当前正在设置的闹钟值 `alarm`

5. **闹钟寄存器模块 `alarm_register`**  
   用于保存最终闹钟值。

   - 复位后 `alarm_data = 32'hFFFF_FFFF`，避免刚复位时 `00-00-00` 误触发闹钟
   - 在 `mode = 2'b01` 的闹钟设置模式下，将 `set_alarm` 输出的 `alarm` 保存到 `alarm_data`
   - 离开闹钟设置模式后，`alarm_data` 保持最后一次设置的闹钟值

6. **闹钟比较模块 `clock_alarm_compare`**  
   比较当前时间 `clock` 和已保存闹钟 `alarm_data`：

   ```verilog
   assign time_up_raw = (clock_input == alarm_input);
   assign time_up = time_up_raw && (mode == 2'b00);
   ```

   仅在 `mode=2'b00`（正常计时模式）下，当前时间等于闹钟寄存器值时，顶层输出 `time_up = 1'b1`。其它模式下 `time_up` 强制为 0，避免在设置时间或闹钟时误触发。

7. **顶层模块 `Clock`**  
   例化并连接以下模块：

   - `delay_ms`
   - `Clock_CNT`
   - `set_alarm`
   - `digit8_digital_tube`
   - `alarm_register`
   - `clock_alarm_compare`

   顶层接口包括：

   | 接口 | 方向 | 说明 |
   | --- | --- | --- |
   | `clk` | input | 系统时钟 |
   | `rst_n` | input | 低电平有效复位 |
   | `num_key` | input | 数字加一按键 |
   | `pos_key` | input | 设置位切换按键 |
   | `mode_key` | input | 模式切换按键 |
   | `enter_key` | input | 确认按键（用于时间设置确认） |
   | `seg` | output | 数码管段选输出 |
   | `sel` | output | 数码管位选输出 |
   | `time_up` | output | 闹钟触发输出 |

8. **模式按键接口 `mode_key` 与内部模式变量 `mode`**  
   顶层模块对外提供 `mode_key` 按键接口，内部通过下降沿检测维护 2 位 `mode` 寄存器。

   ```text
   mode_key按下 -> mode加1
   ```

   `mode` 用于控制数码管显示内容和功能：

   | mode | 显示内容 | 功能 |
   | --- | --- | --- |
   | `2'b00` | 当前时钟时间 | 正常计时 |
   | `2'b01` | 闹钟设置时间 | 设置闹钟 |
   | `2'b10` | 当前时间设置 | 校准当前时间 |
   | `2'b11` | 默认显示 `00-00-00` | 无功能 |

---

## 二、核查需求

1. 核查**基础顶层模块 `Clock`** 整体逻辑，判断是否可正常实现**时间显示**功能。
2. 核查**闹钟设置模块 `set_alarm`、闹钟寄存器 `alarm_register`、比较器 `clock_alarm_compare`、`mode_key` 模式按键和内部 `mode` 变量**的逻辑正确性。
3. 核查 `Clock_CNT` 中新增的**当前时间设置功能**（`mode=2'b10` + `enter_key` 确认）是否正确。
4. 核查顶层新增 `time_up` 接口是否可以正确输出闹钟触发信号。
5. 如果有错误，列举错误位置并完成代码修改。
6. 编写并更新 testbench，对基础计时、时间设置、闹钟设置、模式按键切换、`time_up` 输出进行仿真验证。

---

## 三、已核查并修复的问题

### 1. 顶层基础时间显示链路

基础时间显示链路为：

```text
delay_ms -> Clock_CNT -> digit8_digital_tube
```

核查结果：

- `delay_ms` 可以正常产生周期性 `en` 使能信号。
- `Clock_CNT` 可以根据 `en` 完成毫秒、秒、分、时的进位计数。
- `Clock_CNT` 输出的 `clock` 数据格式为 `HH-MM-SS`。
- `digit8_digital_tube` 可以根据扫描位置选择对应数字，并输出段选 `seg` 与位选 `sel`。

结论：基础顶层模块可以正常实现时间显示功能。

### 2. 数码管驱动模块端口连接问题

原 `digit8_digital_tube.v` 中存在多个模块例化端口名不匹配问题，会导致 Vivado 编译失败。

已修复的问题包括：

- `CNT_8` 输出端口应连接 `.pos(num)`，原代码误写为 `.num(num)`。
- `decoder_3_8` 输入端口应连接 `.pos(num)`，原代码误写为 `.Ain(num)`。
- `select_num` 输入端口应连接 `.pos(num)`，原代码误写为 `.sel(num)`。
- `seven_segment_display` 输入端口应连接 `.num(data_in)`，原代码误写为 `.bin(data_in)`。

### 3. 闹钟设置模块问题

原 `set_alarm` 模块存在以下问题：

- `alarm` 没有复位，仿真中初值可能为未知值 `X`。
- `pos` 原本只有 1 位，但代码中使用了 `3'h0 ~ 3'h7`，位宽不足。
- `num_key`、`pos_key` 被放入异步敏感列表中，不适合作为普通按键设置逻辑。
- 时序逻辑中存在阻塞赋值 `=`，不符合寄存器更新习惯。
- 数字递增没有范围限制，可能出现非法 BCD 值。

已修复为：

- 加入 `rst_n` 复位。
- `pos` 改为 3 位，用于选择 8 个显示位置。
- 对 `num_key`、`pos_key` 进行同步下降沿检测。
- 时序逻辑统一使用非阻塞赋值 `<=`。
- 设置数字范围限制：
  - 秒个位、分个位：`0~9`
  - 秒十位、分十位：`0~5`
  - 时十位：`0~2`
  - 时个位：配合时十位限制为 `0~23`

### 4. `mode_key` 模式按键逻辑

新版顶层模块不再从外部直接输入 `mode[1:0]`，而是新增 `mode_key` 接口。

当前逻辑为：

```verilog
reg [2 - 1 : 0] mode;
reg mode_key_d;
wire mode_key_press;

assign mode_key_press = mode_key_d && !mode_key;

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)begin
        mode <= 2'b0;
        mode_key_d <= 1'b1;
    end
    else begin
        mode_key_d <= mode_key;
        if(mode_key_press) begin
            mode <= mode + 1'b1;
        end
    end
end
```

核查结果：

- 复位后 `mode = 2'b00`，默认显示当前时间。
- `mode_key` 从高电平变为低电平时，检测到一次按键下降沿。
- 每按一次 `mode_key`，内部 `mode` 自动加 1。
- 由于 `mode` 是 2 位寄存器，模式循环顺序为：

  ```text
  00 -> 01 -> 10 -> 11 -> 00
  ```

### 5. 闹钟寄存器与比较器问题

新增闹钟寄存器和比较器后，已修复以下问题：

- 顶层例化 `alarm_register` 时，原连接写成 `.data(aralm)`，`aralm` 拼写错误且未定义，已改为 `.data(alarm)`。
- 顶层 `alarm_data` 由子模块输出驱动，应声明为 `wire`，已由 `reg` 改为 `wire`。
- 原 `alarm_register` 内部同时使用 `alarm_data_register` 和 `alarm_data`，但复位和输出保持逻辑不完整，已简化为单个输出寄存器 `alarm_data`。
- 复位后 `alarm_data` 设置为 `32'hFFFF_FFFF`，避免 `clock = 00-00-00` 时误触发 `time_up`。

当前闹钟触发链路为：

```text
set_alarm设置alarm
        ↓
alarm_register保存alarm_data
        ↓
clock_alarm_compare比较clock与alarm_data
        ↓
time_up_raw && (mode==2'b00)
        ↓
time_up输出闹钟触发信号（仅mode=00有效）
```

### 6. `time_up` 模式门控修复

原 `time_up` 直接由比较器输出驱动，在任何模式下只要 `clock == alarm_data` 就会拉高。这导致在 `mode=10`（设置时间）或 `mode=01`（设置闹钟）时，如果时间和闹钟值碰巧相等，`time_up` 会误触发。

已修复为：

```verilog
wire time_up_raw;
clock_alarm_compare u_clock_alarm_compare(
    .clock_input(clock),
    .alarm_input(alarm_data),
    .time_up(time_up_raw)
);
assign time_up = time_up_raw && (mode == 2'b00);
```

仅在 `mode=2'b00` 正常计时时，闹钟比较结果才输出到 `time_up`。

### 7. Clock_CNT 当前时间设置功能修复

原 `Clock_CNT` 中加入的设置时间功能存在以下问题：

- `input mode` 声明为 1 位，但代码中使用 `mode == 2'b00` 和 `mode == 2'b10` 进行 2 位比较，已改为 `input [2-1:0] mode`。
- 原 BCD 输出组合逻辑中，`s_tens`/`s_ones`/`m_tens`/`m_ones`/`h_tens`/`h_ones` 的赋值使用了错误的二进制计数器映射（如 `s_tens = h_bin / 10`），已修正为正确的对应关系。
- 原逻辑使用 `base_time` + `base_time_temp` 进行时间累加，BCD 加法未处理进位，会导致非法 BCD 值。已改为：
  - 使用 `time_temp` 暂存用户设置的 BCD 时间
  - 按下 `enter_key` 时，将 BCD 转换为二进制加载到 `h_bin`/`m_bin`/`s_bin`
  - 清零 `cnt_ms`，从设定时间继续正常计时
- `enter_key_d` 和 `enter_key_set_d` 未在复位块中初始化，已修复。
- 顶层 `Clock` 中原声明了 `reg set_time_over` 但逻辑已不再使用，已移除。
- 顶层 `Clock_CNT` 例化时丢失了参数覆盖（`.S_MAX`/`.M_MAX`/`.H_MAX`/`.MS_PER_SECOND`），已恢复。
- `digit8_digital_tube` 中 `mode=2'b10` 的显示已正确配置为显示 `clock_data`（用户已自行修改）。

### 8. `mode` 显示切换逻辑

`digit8_digital_tube` 中根据内部 `mode` 选择显示数据：

```verilog
case(mode)
    2'b00: data <= clock_data;    //正常显示时间
    2'b01: data <= alarm_data;    //设置闹钟
    2'b10: data <= clock_data;    //设置时间
    default: data <= 32'h00A00A00;
endcase
```

核查结果：

- `mode = 2'b00` 时显示当前时间。
- `mode = 2'b01` 时显示闹钟设置值。
- `mode = 2'b10` 时显示当前时间（用于校准）。
- `mode = 2'b11` 时显示默认值 `00-00-00`。
- 复位时默认显示 `00-00-00`，随后在 `mode=00` 下显示当前时间数据。

---

## 四、Testbench 更新说明

测试文件 `tb_clock.v` 已根据新版顶层接口同步更新。

### 1. 新增/变更输入输出信号

新版顶层模块输入为：

- `num_key`
- `pos_key`
- `mode_key`
- `enter_key`

其中 `mode_key` 用于替代原先 testbench 直接驱动的 `mode[1:0]`，`enter_key` 用于时间设置确认。

新版顶层模块新增输出：

- `time_up`

现 testbench 已补充：

```verilog
reg mode_key;
reg enter_key;
wire time_up;
reg time_up_seen;
```

并在例化 `Clock` 时连接：

```verilog
.mode_key(mode_key),
.enter_key(enter_key),
.time_up(time_up)
```

### 2. 仿真加速参数

为便于仿真观察，testbench 中使用加速参数：

```verilog
parameter CLK_PERIOD       = 10;
parameter CLK_FREQUENCY    = 1000;
parameter CNT_FREQUENCY    = 200;
parameter MS_PER_SECOND    = 4;
parameter S_MAX            = 59;
parameter M_MAX            = 59;
parameter H_MAX            = 23;
```

其中：

- 每 5 个时钟周期产生一次 `en`。
- 每 4 个 `en` 脉冲进 1 秒。
- 秒、分、时范围分别为：
  - 秒：`0~59`
  - 分：`0~59`
  - 时：`0~23`

### 3. 新增按键任务

testbench 中包含四个 task：

```verilog
press_num_key();
press_pos_key();
press_mode_key();
press_enter_key();
```

并使用 `repeat(n)` 循环简化重复按键操作。

分别用于模拟数字加一按键、选位按键、模式切换按键和确认按键的下降沿。

### 4. `time_up` 自检逻辑

testbench 中新增 `time_up_seen` 标志位：

```verilog
reg time_up_seen;
```

当检测到 `time_up = 1'b1` 时，记录闹钟已经触发：

```verilog
if(time_up) begin
    time_up_seen = 1'b1;
    $display("ALARM HIT: clock=%h alarm_data=%h time_up=%b", uut_clock.clock, uut_clock.alarm_data, time_up);
end
```

仿真结束前检查：

```verilog
if(!time_up_seen) begin
    $display("ERROR: time_up was not asserted when clock reached alarm_data.");
    $stop;
end
else begin
    $display("PASS: time_up asserted when clock matched alarm_data.");
end
```

### 5. 仿真流程

当前仿真流程为：

1. 复位系统。
2. 复位后内部 `mode = 2'b00`，观察当前时间正常计时（从 `00-00-00` 开始）。
3. **时间设置阶段**：按两次 `mode_key` 切换到 `mode=10`，使用 `num_key`/`pos_key` 设置时间为 `20-55-00`（H=20, M=55, S=00），按 `enter_key` 确认。再按两次 `mode_key` 回到 `mode=00`，验证时间从 `20-55-00` 开始计时。
4. **闹钟设置阶段**：按一次 `mode_key` 切换到 `mode=01`，使用 `num_key`/`pos_key` 设置闹钟为 `20-55-10`（H=20, M=55, S=10）。按三次 `mode_key` 回到 `mode=00`。
5. **闹钟触发验证**：等待当前时间从 `20-55-00` 递增到 `20-55-10`，检查 `time_up` 是否在 `clock == alarm_data == 20a55a10` 且 `mode=00` 时拉高。

---

## 五、验证结果

已使用 Vivado 仿真工具完成验证：

```bash
xvlog Clock.srcs/sources_1/new/digit8_digital_tube.v Clock.srcs/sources_1/new/Clock.v Clock.srcs/sim_1/new/tb_clock.v
xelab tb_clock -s tb_clock_sim
xsim tb_clock_sim -runall
```

验证结果：

- `xvlog` 编译通过。
- `xelab` elaboration 通过。
- `xsim` 仿真正常运行到 `$finish`。
- 仿真中可以观察到：
  - 复位后 `alarm_data = ffffffff`，`time_up = 0`，不会误触发闹钟。
  - 复位后内部 `mode=00`，显示当前时间。
  - 时间设置阶段：按下 `enter_key` 后，`h_bin`/`m_bin`/`s_bin` 正确加载为设定的 BCD 值（H=20, M=55, S=00），计时从 `20-55-00` 继续。
  - 闹钟设置阶段：`alarm` 和 `alarm_data` 正确保存为 `20a55a10`。
  - `time_up` 仅在 `mode=00` 时有效，设置时间/闹钟过程中不会误触发。
  - 当前时间到达 `20a55a10` 时，`time_up = 1`。
  - 当前时间离开 `20a55a10` 后，`time_up` 自动回到 `0`。
  - testbench 打印 `PASS: time_up asserted when clock matched alarm_data.`。

---

## 六、当前结论

当前版本中：

1. 基础时间显示功能可以正常工作。
2. `Clock_CNT` 支持通过 `mode=10` + `enter_key` 设置当前时间，BCD 转二进制加载正确。
3. 闹钟设置模块可以正常复位、选位和递增。
4. 顶层通过 `mode_key` 按键维护内部 `mode` 寄存器，外部不再需要直接输入 `mode[1:0]`。
5. `alarm_register` 可以保存闹钟设置值，并在离开设置模式后保持。
6. `clock_alarm_compare` 可以正确比较当前时间与闹钟寄存器值。
7. 顶层 `time_up` 仅在 `mode=00` 正常计时时，当前时间等于闹钟值时拉高，其它模式下强制为 0。
8. 八位数码管扫描、位选、段选连接已修复。
9. `digit8_digital_tube` 支持 `mode=10` 显示当前时间（校准模式）。
10. Testbench 已覆盖基础计时、时间设置（20:55:00）、闹钟设置（20:55:10）、`mode_key` 模式切换和 `time_up` 闹钟触发场景。

因此，当前 `Clock` 顶层模块、`digit8_digital_tube` 显示模块以及 `tb_clock` 测试文件已经可以正常进行编译和仿真验证。
