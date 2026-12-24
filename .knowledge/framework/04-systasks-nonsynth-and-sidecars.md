# 系统调用层（`SysTasks`）、不可综合语法层（`NonSynth`）、伴随文件分离与黑箱 IP 规范手册

关联代码：[`../../basic/Verilog05/SysTasks.lean`](../../basic/Verilog05/SysTasks.lean) | [`../../basic/Verilog05/NonSynth.lean`](../../basic/Verilog05/NonSynth.lean) | 实证用例：[`../../cases/syntax_tests/AGENTS.md`](../../cases/syntax_tests/AGENTS.md)（`ns01..ns03`）

---

## 1. 硬件描绘与非可综合扩展的四层正交组织原则

为了贴合真实流片芯片仓库（既有纯 RTL，又夹带宏控 Debug 代码、Testbench 仿真代码以及仅含仿真模型或无源码的黑箱 IP），`Verilog05` 底座严格按照以下四层边界解耦组织：

1. **第 1 层：核心可综合硬件链（`数据 → 信号 → 逻辑 → 模块`，统一由 `Verilog05.Prelude` 导出）**
   - 只包含纯可综合硬件原语，**零 `IO`、零字符串打印、零延时队列污染**，确保综合等价与 `v05_decide` 证明效率不受任何影响。
2. **第 2 层：系统调用层（独立文件 `Verilog05.SysTasks`，按需导入）**
   - 承载 `IEEE Std 1364-2005` 第 17–18 章系统任务与函数：
     - **四态格式化与十六进制解析**：`VVal.ofHexStr`、`VVal.fmtBin`（`%b`）、`VVal.fmtHex`（`%h`，遵循全位 `x/z` 小写、混合位 `X/Z` 大写的标准半字节规则）、`VVal.fmtDec`（`%0d`，自动区分 `signed`/`unsigned` 与四态 `x/X/z/Z`）；
     - **仿真时间查询**：`sys_time unitsPerCycle offset`（64 位 `$time`）与 `sys_stime`（32 位 `$stime`）；
     - **纯函数打印与停机事件侧通道（`SysTrace := Signal (List SysEvent)`）**：`sys_display` / `sys_display_if`、`sys_write` / `sys_write_if`、`sys_strobe` / `sys_strobe_if`、`sys_monitor` / `sys_monitor_en`、`sys_stop` / `sys_stop_if` / `sys_stop_strict`、`sys_finish` / `sys_finish_if`；
     - **分层事件队列渲染与断言投射**：`SysTrace.renderConsole` 按“活跃区打印 → 遇 `$stop`/`$finish` 当即停机 → 拍末 Postponed 区输出 `.strobe`”顺序生成与 `iverilog` 逐字对齐的控制台输出；`SysTrace.stopFlag : wire 1` 将 `$stop` 升格为可证明恒为 `0` 的形式化安全信号；
     - **存储器镜像加载与辅助调用**：纯函数版 `sys_readmemh` / `sys_readmemb`（支持 `//`、`/* */` 注释、`@hex_addr` 地址跳转与四态字，未初始化槽位维持 `'bx`）、`sys_dumpfile`/`sys_dumpvars`、`sys_random_stream`。
3. **第 3 层：其他不可综合 Verilog 语法层（独立文件 `Verilog05.NonSynth`，按需导入）**
   - **`initial` 上电初态与分段激励**：`InitMode.asicX`（流片默认未复位取 `'bx`）与 `InitMode.simInitial`（采用 `initial` 初值与仿真器第 0 拍对齐）通过 `resolveInit` 切换；`runInitialSchedule` 支持顺序分段 `repeat(n) @(posedge clk)` 激励；
   - **闭环反应式 Testbench 与多拍行为 `task`（`runClosedLoopTB`）**：基于 `Array` 历史记忆化的原始自然数结构递归，将含 `@(posedge clk)`、`while (!ready) @(posedge clk)`、`wait (ack == 1'b1)` 的行为级 `task` / `initial` 状态机与任意标准 `Module` 全因果闭环连接，100% 通过内核停机检查且具备多项式级高速 `#eval` 性能；
   - **`#delay` 延时与微拍时钟**：`stripNbaDelay`（显式审计剥离 RTL 内 `q <= #1 d` 波形观察延时）、`transportDelay`（周期传输延时）、`clockGen halfPeriod`（`forever #5 clk = ~clk`）及遵循表 9-1 的 `isTickPosedge` / `always_tick_posedge`；
   - **`force` / `release` 与 `specify`**：`withForce` / `forceWindow` 按需注入故障覆写，`specifyBlock` 透明剥离路径延时说明块。
4. **第 4 层：伴随 Debug 文件分离与黑箱 IP 统一承接规范**
   - **伴随 Debug 文件分离（推荐翻译模式）**：当简单 RTL 模块内带有宏（如 `` `ifdef ENABLE_DEBUG ``）包裹的调试/断言代码时，将纯硬件输出为 `<Mod>.lean`（若需观测内部局部信号则包装为 `ProbedModule`，对外 `.toModule` 保持纯 `Module`），将不可综合系统调用单独输出至 `<Mod>Debug.lean`（定义 `DebugSidecar`，由 `attachDebug pm sidecar ENABLE_DEBUG` 灵活开关挂载）；
   - **黑箱 IP 承接（不预置死板 SRAM/PLL 硬核模板）**：所有黑箱 IP 统一归结为遵循 `Verilog05` 端口类型的模块表示——提供 `sim_version`（`.v`）的 IP 通过 `Prelude + SysTasks + NonSynth` 直接翻译为 Lean 表示；纯无源码黑箱 IP 使用 `blackBoxStubModule` 作为 `'bx` 缺省编译桩，并由 LLM 或工程师编写带 `realizable` 非空真见证的 `BlackBoxSpec` 进行全称量化组合验证。

---

## 2. 关键语义避坑提示（经 `iverilog -g2005` 实测校准）

1. **Postponed 区 `$strobe` / `$monitor` 观测的是当拍 NBA 更新后的新寄存器值**：
   在周期 `t` 的上升沿（对应仿真时间 `tm t`），活跃区采样旧状态 `reg t`，NBA 区写入新状态（在 `always_posedge` 中存于索引 `t + 1`），而拍末 Postponed 区的 `$strobe` 观测到的是**已更新后的 `reg (t + 1)`** 及当拍线网 `wire t`（详见 `Ns03TbForceAndTask.lean`）。
2. **四态 `if (cond)` 下系统任务的触发条件**：
   按 `IEEE 1364-2005` 第 9.4 节，在仿真器中当 `cond` 为 `1'bx` 或 `1'bz` 时，`if (cond) $stop;` **不会**进入真分支（即 `VVal.isSimTrue` 为 `false`）。因此：
   - 与 `iverilog` 做控制台日志对拍时，使用 `sys_display_if` / `sys_stop_if`（基于 `isSimTrue`）；
   - 做流片级无 X 严格形式化安全证明时，若希望同时拦截条件变成 `'bx` 的隐患，优先使用 `sys_stop_strict`（基于 `isDefFalse`，要求错误条件确定为 `1'b0`）。
