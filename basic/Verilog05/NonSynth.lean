/-
  Verilog05.NonSynth
  硬件描绘第 3 层与第 4 层扩展：其他不可综合 Verilog-2005 语法、伴随调试挂载与通用黑箱接口层。

  覆盖范围（独立于 `Verilog05.Prelude`，按需导入）：
  1. `initial` 初态语义切换（`InitMode.asicX` vs `InitMode.simInitial`）与分段多拍 `initial` 激励发生器（`runInitialSchedule`）；
  2. 闭环反应式 Testbench / 多拍行为级 `task` 驱动器（`runClosedLoopTB`，支持 `@(posedge clk)`、`wait(cond)`、`while(!ready)` 与任意标准 `Module` 的无死锁全因果闭环组合）；
  3. `#delay` 延时控制：触发器单元延时剥离标记 `stripNbaDelay`、周期传输延时 `transportDelay`、`forever #half clk = ~clk` 时钟发生器 `clockGen` 与亚周期微拍上升沿触发器 `always_tick_posedge`；
  4. `force` / `release` 过程连续强制覆写（`withForce`、`forceWindow`）与 `specify ... endspecify` 物理说明块剥离（`specifyBlock`）；
  5. 跨模块白盒只读层次探针（`ProbedModule`）与伴随调试文件无侵入挂载机制（`DebugSidecar` / `attachDebug`，支撑“纯硬件文件 + 独立不可综合调试文件”解耦模式）；
  6. 通用无源码黑箱 IP 空壳与假设-保证规格承接规范（`blackBoxStubModule` / `BlackBoxSpec`，附带 `realizable` 非空真见证约束，不预绑特定硬核实现）。
-/
import Verilog05.SysTasks

namespace Verilog05

/-! ### 1. `initial` 上电初态语义开关与分段顺序过程激励 -/

/-- 寄存器与存储器的第 `0` 拍上电初态解释模式：
    - `asicX`：ASIC 流片形式化验证默认模式，未显式复位的变量第 `0` 拍严格取全 `'bx`（防止仿真 `initial` 掩盖硅片漏复位缺陷）；
    - `simInitial`：行为级仿真与 FPGA 对齐模式，第 `0` 拍采用 `initial` 块或声明期赋予的初值。 -/
inductive InitMode : Type where
  | asicX      : InitMode
  | simInitial : InitMode
  deriving DecidableEq, Repr, Inhabited

/-- 按所选初态模式决议寄存器初值（对照 `initial q = simVal;` 或 `reg [7:0] q = simVal;`）。 -/
@[simp] def resolveInit {α : Type} [HasInitX α] (mode : InitMode) (simVal : α) : α :=
  match mode with
  | .asicX      => HasInitX.initX
  | .simInitial => simVal

/-- 多拍顺序分段 `initial` 激励发生器：
    对照 `initial begin sig = v0; repeat(n0) @(posedge clk); sig = v1; repeat(n1) @(posedge clk); ... sig = holdAfter; end`。
    依次按 `(持续拍数, 输出值)` 列表驱动信号，全部片段执行完毕后恒定保持 `holdAfter`。 -/
def runInitialSchedule {α : Type} (holdAfter : α) (segments : List (Nat × α)) : Signal α :=
  let rec lookup (segs : List (Nat × α)) (t : Nat) : α :=
    match segs with
    | [] => holdAfter
    | (dur, v) :: rest =>
      if t < dur then v else lookup rest (t - dur)
  fun t => lookup segments t

/-! ### 2. 闭环反应式 Testbench 过程块与多拍行为级 `task` 驱动器 -/

/-- 内部历史缓存辅助函数：以自然数原始结构递归在 `Array TBState` 中记忆化前 `t + 1` 拍状态，
    将闭环反应式仿真的求值复杂度从指数级降为多项式级（千拍闭环仅需毫秒级时间，且无需 `WellFounded.fix` 包装）。 -/
def runClosedLoopTBHist {TBState RawIn RawOut : Type}
    (tbInit : TBState)
    (tbDrive : TBState → RawIn)
    (dutAt : (Nat → RawIn) → Nat → RawOut)
    (tbStep : Nat → TBState → RawOut → TBState) : Nat → Array TBState
  | 0 => #[tbInit]
  | t + 1 =>
    let prevArr := runClosedLoopTBHist tbInit tbDrive dutAt tbStep t
    let rawIn : Nat → RawIn := fun k => tbDrive (prevArr[k]?.getD tbInit)
    let curTb  := prevArr[t]?.getD tbInit
    let curOut := dutAt rawIn t
    prevArr.push (tbStep t curTb curOut)

/-- 将含 `@(posedge clk)`、`wait(dut_out)`、`while (!ready) @(posedge clk)` 及多拍行为级 `task` 调用的反应式 Testbench
    与**任意标准 `Module`** 闭环连接的总函数（100% 通过 Lean 4 内核原始结构递归检查，无需 `partial` 或 `unsafe`）：
    - `tbInit`：Testbench 在 `t = 0` 时刻的初始过程状态（含程序计数器 `pc`、`task` 局部变量及激励寄存器）；
    - `tbDrive`：由当前 Testbench 状态投射出当拍施加给 DUT 的原始输入值；
    - `dutAt`：给定输入轨迹采样 DUT 在第 `t` 拍的输出快照（对一切因果同步/组合 `Module`，第 `t` 拍输出仅依赖 `0 .. t` 拍输入）；
    - `tbStep`：在第 `t` 个时钟沿读取当拍 `tbState` 与当拍 `dutOut`，推进 Testbench 状态至第 `t + 1` 拍。 -/
def runClosedLoopTB {TBState RawIn RawOut : Type}
    (tbInit : TBState)
    (tbDrive : TBState → RawIn)
    (dutAt : (Nat → RawIn) → Nat → RawOut)
    (tbStep : Nat → TBState → RawOut → TBState) : Signal TBState :=
  fun t => (runClosedLoopTBHist tbInit tbDrive dutAt tbStep t)[t]?.getD tbInit

/-! ### 3. `#delay` 延时控制、时钟发生器（`forever #half clk = ~clk`）与亚周期微拍触发 -/

/-- 非阻塞赋值内嵌单元延时剥离标记（对照流片 RTL 中常见的波形观察宏 `q <= #1 d;` 或 ``q <= #`DLY d;``）：
    在单一同步采样时钟域且单元延时小于时钟周期时，逻辑状态转移与零附加延时严格等价，同时在译后代码中保留显式可审计痕迹。 -/
@[simp] def stripNbaDelay {α : Type} (_delayUnits : Nat) (rhs : α) : α := rhs

/-- 周期粒度传输延时线（对照 `assign #(d * T_clk) y = x;`）：前 `delayCycles` 拍处于未知初态 `'bx`，之后输出 `sig (t - delayCycles)`。 -/
def transportDelay {α : Type} [HasInitX α] (delayCycles : Nat) (sig : Signal α) : Signal α :=
  fun t => if t < delayCycles then HasInitX.initX else sig (t - delayCycles)

@[simp] theorem transportDelay_zero_delay {α : Type} [HasInitX α] (sig : Signal α) :
    transportDelay 0 sig = sig := by
  funext t
  simp [transportDelay]

/-- 亚周期离散微拍（`Tick`）时钟发生器（对照 `initial begin clk = initVal; forever #halfPeriod clk = ~clk; end`）：
    以最小时间步为单位 `tick : Nat`，每经过 `halfPeriod` 个微拍翻转一次电平。 -/
def clockGen (halfPeriod : Nat) (initHigh : Bool := false) : wire 1 :=
  fun tick =>
    if halfPeriod == 0 then
      if initHigh then 1 else 0
    else
      let flipped := ((tick / halfPeriod) % 2) == 1
      if flipped != initHigh then 1 else 0

/-- 遵循 IEEE 1364-2005 表 9-1 的微拍上升沿（`posedge`）检测谓词：
    检测时钟信号从第 `tick` 微拍到第 `tick + 1` 微拍是否发生正向跳变（标准二值 `0 → 1`，以及四态 `0 → x/z` 或 `x/z → 1`）。 -/
def isTickPosedge (clk : wire 1) (tick : Nat) : Bool :=
  let b0 := (clk tick).vec.getBit 0
  let b1 := (clk (tick + 1)).vec.getBit 0
  match b0, b1 with
  | .v0, .v1 | .v0, .vx | .v0, .vz => true
  | .vx, .v1 | .vz, .v1            => true
  | _,   _                         => false

/-- 亚周期微拍级边沿触发时序块（用于多延时/多相位异步 Testbench 仿真）：
    仅在 `isTickPosedge clk tick = true` 的微拍执行状态更新 `next tick prev`，其余微拍保持原状态不变。 -/
def always_tick_posedge {α : Type} [HasInitX α]
    (clk : wire 1)
    (next : Nat → α → α)
    (init : α := HasInitX.initX) : Signal α
  | 0     => init
  | k + 1 =>
    let prev := always_tick_posedge clk next init k
    if isTickPosedge clk k then next k prev else prev

/-! ### 4. `force` / `release` 强制覆写与 `specify ... endspecify` 说明块 -/

/-- 过程连续强制覆写组合子（对照 Testbench 故障注入 `force target = val; ... release target;`）：
    - 当 `forceCmd t = some v`（处于 `force` 激活窗口）时，无视原驱动强制输出 `v`；
    - 当 `forceCmd t = none`（未 `force` 或已执行 `release`）时，无损透传原电路信号 `normalSig t`。 -/
@[simp] def withForce {s : Signedness} {w : Nat}
    (forceCmd : Signal (Option (VVal s w)))
    (normalSig : Signal (VVal s w)) : wire w s :=
  fun t =>
    match forceCmd t with
    | some v => v
    | none   => normalSig t

@[simp] theorem withForce_none {s : Signedness} {w : Nat} (normalSig : Signal (VVal s w)) :
    withForce (fun _ => none) normalSig = normalSig := rfl

/-- 构造在半开周期区间 `[startCycle, endCycle)` 内激活 `force sig = forcedVal`、到达 `endCycle` 自动 `release` 的控制流。 -/
@[simp] def forceWindow {s : Signedness} {w : Nat}
    (startCycle endCycle : Nat) (forcedVal : VVal s w) : Signal (Option (VVal s w)) :=
  fun t => if startCycle ≤ t && t < endCycle then some forcedVal else none

/-- `specify ... endspecify` 路径延时说明块的功能层透明包装器：
    保留源码中的路径延时规格描述 `_specDesc` 供文档审计，在功能与等价性证明中零开销直通。 -/
@[simp] def specifyBlock {α : Type} (_specDesc : String) (functionalOut : α) : α :=
  functionalOut

/-! ### 5. 白盒只读层次探针与伴随 Debug 文件分离挂载（纯硬件 + 独立调试文件范式） -/

/-- 附带内部白盒只读探针束 `Probes` 的模块包装器（支撑跨模块层次路径读取 `top.u_sub.reg_x` 与独立伴随断言文件）：
    - 通过 `.toModule` 可零开销投影回纯黑盒端口签名 `Module InPorts OutPorts`；
    - 需要挂载调试打印或白盒属性时，通过 `.run` 同时获取 `(OutPorts, Probes)`。 -/
structure ProbedModule (InPorts OutPorts Probes : Type) where
  mk ::
  run : InPorts → OutPorts × Probes

namespace ProbedModule

/-- 投影回标准纯硬件 `Module InPorts OutPorts`（丢弃白盒探针，供上层纯 RTL 例化无缝复用）。 -/
@[simp] def toModule {InPorts OutPorts Probes : Type}
    (pm : ProbedModule InPorts OutPorts Probes) : Module InPorts OutPorts :=
  Module.mk fun inp => (pm.run inp).1

/-- 提取给定输入下的内部白盒探针信号束。 -/
@[simp] def probes {InPorts OutPorts Probes : Type}
    (pm : ProbedModule InPorts OutPorts Probes) (inp : InPorts) : Probes :=
  (pm.run inp).2

end ProbedModule

/-- 独立于主硬件文件的伴随调试/断言观察器（类似 SystemVerilog `bind` 机制）：
    将原 Verilog 中由 `` `ifdef DEBUG `` 或 `translate_off` 控制的所有 `$display`、`$monitor`、`$stop` 剥离到独立文件中，
    只读观测 `(InPorts, OutPorts, Probes)` 并产出 `SysTrace`，使主硬件模型保持 100% 纯可综合！ -/
structure DebugSidecar (InPorts OutPorts Probes : Type) where
  observe : InPorts → OutPorts → Probes → SysTrace

/-- 按宏开关 `macroEnabled`（如 `ENABLE_DEBUG : Bool`）将伴随调试器挂载到被测模块上：
    - `macroEnabled = true` 时激活伴随日志与 `$stop` 监测轨迹；
    - `macroEnabled = false` 时直接输出空事件流 `SysTrace.empty`。 -/
@[simp] def attachDebug {InPorts OutPorts Probes : Type}
    (pm : ProbedModule InPorts OutPorts Probes)
    (sidecar : DebugSidecar InPorts OutPorts Probes)
    (macroEnabled : Bool := true)
    (inp : InPorts) : OutPorts × SysTrace :=
  let (out, prb) := pm.run inp
  (out, if macroEnabled then sidecar.observe inp out prb else SysTrace.empty)

/-! ### 6. 通用无源码黑箱 IP 空壳与规格约束接口约定（不绑定特定硬核实现） -/

/-- 为任意由 `wire` / `reg` 组成的输出端口束提供恒吐全 `'bx` 的缺省未知信号流。 -/
class HasInitSignalX (Ports : Type) where
  initSignalX : Ports

instance {α : Type} [HasInitX α] : HasInitSignalX (Signal α) where
  initSignalX := fun _ => HasInitX.initX

instance {α β : Type} [HasInitSignalX α] [HasInitSignalX β] : HasInitSignalX (α × β) where
  initSignalX := (HasInitSignalX.initSignalX, HasInitSignalX.initSignalX)

instance : HasInitSignalX Unit where
  initSignalX := ()

/-- 纯无源码黑箱 IP 的缺省可编译空壳模块（所有输出端口恒输出全 `'bx`，杜绝“空壳置零”掩盖未隔离依赖）。 -/
@[simp] def blackBoxStubModule (InPorts OutPorts : Type) [HasInitSignalX OutPorts] :
    Module InPorts OutPorts :=
  Module.mk fun _ => HasInitSignalX.initSignalX

/-- 通用黑箱 IP 形式化规格接口约定（供工程师或 LLM 针对具体无源码 IP 编写假设-保证契约，全程不引入 `C0` 命题 `axiom`）：
    - `assumeEnv`：父模块驱动该 IP 必须满足的输入协议约束；
    - `guaranteeIP`：该 IP 数据手册承诺的输入-输出关系；
    - `realizable`：非空真性见证（证明在任意合法输入下至少存在一组满足承诺的输出，防止契约自身前后矛盾导致空真伪证明）。 -/
structure BlackBoxSpec (InPorts OutPorts : Type) where
  assumeEnv   : InPorts → Prop
  guaranteeIP : InPorts → OutPorts → Prop
  realizable  : ∀ inp, assumeEnv inp → ∃ out, guaranteeIP inp out

end Verilog05
