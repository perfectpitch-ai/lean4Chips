/-
  Verilog05.SysTasks
  硬件描绘第 2 层扩展：Verilog-2005 系统任务与系统函数语义层（IEEE Std 1364-2005 第 17–18 章）。

  设计原则（正交独立文件，纯核零污染）：
  1. 本模块独立于 `Verilog05.Prelude`：纯可综合 RTL 模块无需导入本文件；含调试打印、断言陷阱、
     存储器镜像加载或仿真激励的模块（或其伴随 Debug 文件）按需 `import Verilog05.SysTasks`。
  2. 零 `IO` 单子污染：`$display` / `$write` / `$strobe` / `$monitor` / `$stop` / `$finish`
     统一映射至纯函数离散周期事件流 `SysTrace := Signal (List SysEvent)`：
     - 在 `#eval` 可执行仿真中，由 `SysTrace.renderConsole` 按 IEEE 分层事件队列顺序渲染控制台文本并在 `$stop`/`$finish` 拍精确停机；
     - 在形式化验证中，由 `SysTrace.stopFlag` 将 `$stop` 异常陷阱直接投射为 `wire 1` 信号，支持用 `v05_decide` 或归纳法证明“异常陷阱永不触发”。
  3. 完整支持四态十六进制/二进制/十进制格式化（`%h`/`%b`/`%0d`）与带注释、`@addr` 地址跳转指令的 `$readmemh` / `$readmemb` 纯函数镜像解析。
-/
import Verilog05.Prelude

namespace Verilog05

/-! ### 1. 四态十六进制字面量解析与 IEEE 1364-2005 标准格式化（`%b` / `%h` / `%0d`） -/

namespace FourVec

/-- 单十六进制字符转 4 位 `Logic4` 列表（MSB 在前，兼容 `'x'/'X'`、`'z'/'Z'/'?'` 与分隔符 `'_'`）。 -/
def parseHexChar (c : Char) : List Logic4 :=
  let b (b3 b2 b1 b0 : Logic4) : List Logic4 := [b3, b2, b1, b0]
  match c with
  | '0'       => b .v0 .v0 .v0 .v0
  | '1'       => b .v0 .v0 .v0 .v1
  | '2'       => b .v0 .v0 .v1 .v0
  | '3'       => b .v0 .v0 .v1 .v1
  | '4'       => b .v0 .v1 .v0 .v0
  | '5'       => b .v0 .v1 .v0 .v1
  | '6'       => b .v0 .v1 .v1 .v0
  | '7'       => b .v0 .v1 .v1 .v1
  | '8'       => b .v1 .v0 .v0 .v0
  | '9'       => b .v1 .v0 .v0 .v1
  | 'a' | 'A' => b .v1 .v0 .v1 .v0
  | 'b' | 'B' => b .v1 .v0 .v1 .v1
  | 'c' | 'C' => b .v1 .v1 .v0 .v0
  | 'd' | 'D' => b .v1 .v1 .v0 .v1
  | 'e' | 'E' => b .v1 .v1 .v1 .v0
  | 'f' | 'F' => b .v1 .v1 .v1 .v1
  | 'x' | 'X' => b .vx .vx .vx .vx
  | 'z' | 'Z' | '?' => b .vz .vz .vz .vz
  | '_'       => []
  | _         => b .vx .vx .vx .vx

/-- 按 IEEE 1364-2005 第 3.5.1 节解析十六进制四态字符串（如 `"a5"`、`"f_x0"`、`"zz"`）：
    不足目标位宽 `w` 时，若最左侧显式位为 `x`/`z` 则高位相应补 `x`/`z`，否则补 `0`；超出 `w` 位时截留低 `w` 位。 -/
def ofHexStr (w : Nat) (s : String) : FourVec w :=
  let parsed : List Logic4 := s.toList.foldr (fun c acc => parseHexChar c ++ acc) []
  let padBit : Logic4 :=
    match parsed.head? with
    | some .vx => .vx
    | some .vz => .vz
    | _        => .v0
  let padded : List Logic4 :=
    if parsed.length < w then
      List.replicate (w - parsed.length) padBit ++ parsed
    else
      parsed.drop (parsed.length - w)
  let mkPlane (proj : Logic4 → Bool) : BitVec w :=
    -- 自 MSB 向 LSB 单趟 O(w) 线性折叠构造平面值（替代原先 O(w²) 的 `lsbFirst[i]?` + 逐位左移，使 96-bit+ 宽存储器在内核 `decide` 下毫秒级归约）
    let natVal := padded.foldl (fun acc x => acc * 2 + (if proj x then 1 else 0)) 0
    BitVec.ofNat w natVal
  { val := mkPlane (fun x => (x.toPair).1),
    xz  := mkPlane (fun x => (x.toPair).2) }

end FourVec

namespace VVal

/-- 解析十六进制四态字面量字符串为 `VVal sign w`（对照 `8'ha5`、`16'shff_x0`）。 -/
def ofHexStr (w : Nat) (str : String) (sign : Signedness := .unsigned) : VVal sign w :=
  ⟨FourVec.ofHexStr w str⟩

/-- 对应 `$display` 中的 `%b` 格式符：输出不含位宽前缀的纯四态二进制位串（如 `"001010x0"`）。 -/
def fmtBin {s : Signedness} {w : Nat} (x : VVal s w) : String :=
  if w == 0 then ""
  else
    let bits := (List.range w).reverse.map fun i => (x.vec.getBit i).toChar
    String.ofList bits

/-- 对应 `$display` 中的 `%h` / `%x` 格式符（严格遵循 IEEE 1364-2005 第 17.1.1.3 节四态半字节规则）：
    每 4 bit 为一组（最高组可不足 4 bit）：
    - 组内全为 `x` 输出小写 `'x'`；仅部分位为 `x` 输出大写 `'X'`；
    - 组内无 `x` 且全为 `z` 输出小写 `'z'`；部分位为 `z` 输出大写 `'Z'`；
    - 组内全为确定二值时输出小写十六进制 `'0'..'9','a'..'f'`。 -/
def fmtHex {s : Signedness} {w : Nat} (x : VVal s w) : String :=
  if w == 0 then ""
  else
    let numNibbles := (w + 3) / 4
    let hexDigit (n : Nat) : Char :=
      match n with
      | 0 => '0' | 1 => '1' | 2 => '2' | 3 => '3'
      | 4 => '4' | 5 => '5' | 6 => '6' | 7 => '7'
      | 8 => '8' | 9 => '9' | 10 => 'a' | 11 => 'b'
      | 12 => 'c' | 13 => 'd' | 14 => 'e' | _ => 'f'
    let renderNibble (nibIdx : Nat) : Char :=
      let lo := nibIdx * 4
      let len := Nat.min 4 (w - lo)
      let bits : List Logic4 := (List.range len).map fun k => x.vec.getBit (lo + k)
      let allX := bits.all (· == .vx)
      let anyX := bits.any (· == .vx)
      let allZ := bits.all (· == .vz)
      let anyZ := bits.any (· == .vz)
      if allX then 'x'
      else if anyX then 'X'
      else if allZ then 'z'
      else if anyZ then 'Z'
      else
        let valNat := (List.range len).foldl (fun acc k =>
          if x.vec.getBit (lo + k) == .v1 then acc + (1 <<< k) else acc) 0
        hexDigit valNat
    let chars := (List.range numNibbles).reverse.map renderNibble
    String.ofList chars

/-- 对应 `$display` 中的 `%0d` 格式符（遵循 IEEE 1364-2005 第 17.1.1.2 节四态十进制规则）：
    - 全二值时按 `Signedness` 输出无前导空格的无符号自然数或有符号十进制整数；
    - 全位 `x` 输出 `"x"`，部分位 `x` 输出 `"X"`；无 `x` 时全位 `z` 输出 `"z"`，部分位 `z` 输出 `"Z"`。 -/
def fmtDec {s : Signedness} {w : Nat} (x : VVal s w) : String :=
  if x.isTwoState then
    match s with
    | .unsigned => toString x.vec.val.toNat
    | .signed   => toString x.vec.val.toInt
  else
    let bits := (List.range w).map fun i => x.vec.getBit i
    if bits.all (· == .vx) then "x"
    else if bits.any (· == .vx) then "X"
    else if bits.all (· == .vz) then "z"
    else "Z"

/-- IEEE 1364-2005 第 9.4 节过程块条件仿真真值判定：
    仅当归约或结果为确定二值 `1'b1` 时返回 `true`（若为 `1'b0`、`1'bx` 或 `1'bz`，仿真器中的过程 `if` 均不进入真分支）。 -/
@[simp] def isSimTrue {s : Signedness} {w : Nat} (cond : VVal s w) : Bool :=
  let r := cond.redOr.vec
  r.xz == 0#1 && r.val == 1#1

/-- 形式化严格假值判定（无 X 保守安全准则）：
    仅当归约或结果为确定二值 `1'b0` 时返回 `true`（若条件为 `'bx`/`'bz` 也视作潜在危险，不允许蒙混过关）。 -/
@[simp] def isDefFalse {s : Signedness} {w : Nat} (cond : VVal s w) : Bool :=
  let r := cond.redOr.vec
  r.xz == 0#1 && r.val == 0#1

end VVal

/-! ### 2. 仿真时间查询系统函数（`$time` / `$stime` — IEEE 1364-2005 第 17.7 节） -/

/-- 系统函数 `$time`：返回 64 位无符号当前仿真时间信号。
    - `unitsPerCycle`：每个采样时钟周期对应的时间单位数（例如 `10` 对应 `#5 clk = ~clk` 的 `10ns` 周期）；
    - `offset`：首个采样点相对于仿真 `0` 时刻的时间偏移（例如上升沿在 `t = 5ns` 到来时取 `offset = 5`）。 -/
@[simp] def sys_time (unitsPerCycle : Nat := 1) (offset : Nat := 0) : wire 64 .unsigned :=
  fun t => OfNat.ofNat (offset + t * unitsPerCycle)

/-- 系统函数 `$stime`：返回 32 位无符号当前仿真时间信号。 -/
@[simp] def sys_stime (unitsPerCycle : Nat := 1) (offset : Nat := 0) : wire 32 .unsigned :=
  fun t => OfNat.ofNat (offset + t * unitsPerCycle)

/-! ### 3. 打印输出与仿真控制事件流（`$display` / `$write` / `$strobe` / `$monitor` / `$stop` / `$finish`） -/

/-- 单个时钟周期内触发的纯数据系统任务事件（按 IEEE 分层事件队列区分活跃区打印、Postponed 区采样与停机请求）。 -/
inductive SysEvent : Type where
  /-- `$display` / `$displayh` / `$displayb`：活跃区立即输出并附加换行符 -/
  | display (msg : String)
  /-- `$write`：活跃区立即输出，不附加换行符 -/
  | write   (msg : String)
  /-- `$strobe` / `$monitor`：当前时间步末尾 Postponed 区稳定后输出并附加换行符 -/
  | strobe  (msg : String)
  /-- `$stop`：暂停/中止仿真（常用于 RTL 内嵌异常断言陷阱） -/
  | stop    (loc : String := "")
  /-- `$finish` / `$finish(n)`：正常或带状态码结束整个仿真 -/
  | finish  (code : Nat := 0) (loc : String := "")
  deriving DecidableEq, Repr, Inhabited

/-- 贯穿整个时钟周期轨迹的纯函数系统事件侧通道。 -/
abbrev SysTrace : Type := Signal (List SysEvent)

namespace SysTrace

/-- 空系统事件轨迹（无任何打印或停机事件）。 -/
@[simp] def empty : SysTrace := fun _ => []

/-- 按过程语句书写顺序合并多条 `SysTrace` 侧通道。 -/
@[simp] def append (a b : SysTrace) : SysTrace :=
  fun t => a t ++ b t

/-- 顺序合并任意多条 `SysTrace` 侧通道列表。 -/
def merge (traces : List SysTrace) : SysTrace :=
  fun t => traces.foldr (fun tr acc => tr t ++ acc) []

/-- 判定第 `t` 拍是否触发了 `$stop` 事件。 -/
@[simp] def hasStopAt (tr : SysTrace) (t : Nat) : Bool :=
  (tr t).any fun
    | .stop _ => true
    | _       => false

/-- 判定第 `t` 拍是否触发了 `$finish` 事件。 -/
@[simp] def hasFinishAt (tr : SysTrace) (t : Nat) : Bool :=
  (tr t).any fun
    | .finish _ _ => true
    | _           => false

/-- 将侧通道中的 `$stop` 投射为标准 1-bit 硬件监测线网（`1` 表示当拍触发 `$stop`，`0` 表示正常）：
    支持直接在定理中陈述 `∀ t, tr.stopFlag t = 0` 并交由 `v05_decide` 或归纳法证明！ -/
@[simp] def stopFlag (tr : SysTrace) : wire 1 :=
  fun t => if tr.hasStopAt t then 1 else 0

/-- 将侧通道中的 `$finish` 投射为标准 1-bit 监测线网。 -/
@[simp] def finishFlag (tr : SysTrace) : wire 1 :=
  fun t => if tr.hasFinishAt t then 1 else 0

/-- 按 IEEE 1364-2005 第 11.4 节分层事件队列语义渲染前 `maxCycles` 拍的控制台输出文本：
    - 同拍内活跃区（`.display` / `.write`）按语句顺序先执行；
    - 若活跃区遇到 `.stop` 或 `.finish`，当即在当前位置停机（当拍尚未到达的后续语句与 Postponed 区 `.strobe` 不再执行，与 `iverilog`/`vvp` 完全一致！）；
    - 若当拍未停机，则在拍末统一输出当拍所有 `.strobe` / `$monitor` 行，再进入下一拍。 -/
def renderConsole (maxCycles : Nat) (tr : SysTrace) (showStopBanner : Bool := false) : String :=
  let rec stepEvents (evs : List SysEvent) (activeOut : String) (strobes : List String) :
      String × Bool :=
    match evs with
    | [] =>
      let postOut := strobes.reverse.foldl (fun acc s => acc ++ s ++ "\n") activeOut
      (postOut, false)
    | ev :: rest =>
      match ev with
      | .display m => stepEvents rest (activeOut ++ m ++ "\n") strobes
      | .write m   => stepEvents rest (activeOut ++ m) strobes
      | .strobe m  => stepEvents rest activeOut (m :: strobes)
      | .stop loc  =>
        let banner := if showStopBanner then s!"$stop({loc})\n" else ""
        (activeOut ++ banner, true)
      | .finish code loc =>
        let banner := if showStopBanner then s!"$finish({code}, {loc})\n" else ""
        (activeOut ++ banner, true)
  let rec loop (t : Nat) (acc : String) : String :=
    if t ≥ maxCycles then acc
    else
      let (acc', halted) := stepEvents (tr t) acc []
      if halted then acc' else loop (t + 1) acc'
  termination_by maxCycles - t
  loop 0 ""

end SysTrace

/-- 无条件 `$display` 系统任务（每拍活跃区输出一行并自动换行）。 -/
@[simp] def sys_display (msgFn : Nat → String) : SysTrace :=
  fun t => [.display (msgFn t)]

/-- 条件受控的 `$display` 系统任务（对照 `if (cond) $display(...);`，遵循 IEEE 1364-2005 第 9.4 节四态 `if` 真值规则）。 -/
@[simp] def sys_display_if {sc : Signedness} {wc : Nat}
    (cond : Signal (VVal sc wc)) (msgFn : Nat → String) : SysTrace :=
  fun t => if (cond t).isSimTrue then [.display (msgFn t)] else []

/-- 无条件 `$write` 系统任务（不自动换行）。 -/
@[simp] def sys_write (msgFn : Nat → String) : SysTrace :=
  fun t => [.write (msgFn t)]

/-- 条件受控的 `$write` 系统任务（对照 `if (cond) $write(...);`）。 -/
@[simp] def sys_write_if {sc : Signedness} {wc : Nat}
    (cond : Signal (VVal sc wc)) (msgFn : Nat → String) : SysTrace :=
  fun t => if (cond t).isSimTrue then [.write (msgFn t)] else []

/-- 无条件 `$strobe` 系统任务（拍末 Postponed 区采样输出）。 -/
@[simp] def sys_strobe (msgFn : Nat → String) : SysTrace :=
  fun t => [.strobe (msgFn t)]

/-- 条件受控的 `$strobe` 系统任务（对照 `if (cond) $strobe(...);`）。 -/
@[simp] def sys_strobe_if {sc : Signedness} {wc : Nat}
    (cond : Signal (VVal sc wc)) (msgFn : Nat → String) : SysTrace :=
  fun t => if (cond t).isSimTrue then [.strobe (msgFn t)] else []

/-- `$monitor` 持续监测系统任务（遵循 IEEE 1364-2005 第 17.1.3 节变更触发规则）：
    当处于起始拍 `t = 0`，或被观测格式化文本相较上一拍发生变化时，于拍末 Postponed 区输出一行。 -/
def sys_monitor (msgFn : Nat → String) : SysTrace
  | 0     => [.strobe (msgFn 0)]
  | t + 1 => if msgFn (t + 1) != msgFn t then [.strobe (msgFn (t + 1))] else []

/-- 带使能开关的 `$monitor`（对照 `$monitoron` / `$monitoroff` 动态开关控制）。 -/
def sys_monitor_en {sc : Signedness} {wc : Nat}
    (enable : Signal (VVal sc wc)) (msgFn : Nat → String) : SysTrace
  | 0 => if (enable 0).isSimTrue then [.strobe (msgFn 0)] else []
  | t + 1 =>
    if (enable (t + 1)).isSimTrue then
      if !(enable t).isSimTrue || msgFn (t + 1) != msgFn t then
        [.strobe (msgFn (t + 1))]
      else []
    else []

/-- 无条件 `$stop` 系统任务。 -/
@[simp] def sys_stop (loc : String := "") : SysTrace :=
  fun _ => [.stop loc]

/-- 条件受控的 `$stop` 系统任务（对照 `if (err_cond) $stop;`）。 -/
@[simp] def sys_stop_if {sc : Signedness} {wc : Nat}
    (cond : Signal (VVal sc wc)) (loc : String := "") : SysTrace :=
  fun t => if (cond t).isSimTrue then [.stop loc] else []

/-- 严格无 X 形式化安全陷阱（比仿真 `$stop` 更保守：当 `errCond` 为 `1'b1` 或未知 `'bx`/`'bz` 时均触发 `.stop`，专用于拦截 X 泄露！）。 -/
@[simp] def sys_stop_strict {sc : Signedness} {wc : Nat}
    (errCond : Signal (VVal sc wc)) (loc : String := "") : SysTrace :=
  fun t => if (errCond t).isDefFalse then [] else [.stop loc]

/-- 无条件 `$finish` 系统任务。 -/
@[simp] def sys_finish (code : Nat := 0) (loc : String := "") : SysTrace :=
  fun _ => [.finish code loc]

/-- 条件受控的 `$finish` 系统任务（对照 `if (done_cond) $finish;`）。 -/
@[simp] def sys_finish_if {sc : Signedness} {wc : Nat}
    (cond : Signal (VVal sc wc)) (code : Nat := 0) (loc : String := "") : SysTrace :=
  fun t => if (cond t).isSimTrue then [.finish code loc] else []

/-! ### 4. 存储器镜像文件解析系统任务（`$readmemh` / `$readmemb` — IEEE 1364-2005 第 17.2.8 节） -/

namespace ReadMemParser

/-- 词法扫描注释状态机。 -/
inductive CommentMode : Type where
  | normal      : CommentMode
  | lineComment : CommentMode
  | blockComment : CommentMode

/-- 剥离 `$readmemh`/`$readmemb` 数据文本中的 `// ...` 单行注释与 `/* ... */` 块注释，并按空白字符切分为词元列表（全程尾递归，避免长镜像文本在内核 `decide` 归约时栈深度溢出）。 -/
def tokenize (content : String) : List String :=
  let rec stripComments (cs : List Char) (mode : CommentMode) (acc : List Char) : List Char :=
    match cs, mode with
    | [], _ => acc.reverse
    | c :: rest, .lineComment =>
      if c == '\n' then stripComments rest .normal (' ' :: acc)
      else stripComments rest .lineComment acc
    | '*' :: '/' :: rest, .blockComment =>
      stripComments rest .normal (' ' :: acc)
    | _ :: rest, .blockComment =>
      stripComments rest .blockComment acc
    | '/' :: '/' :: rest, .normal =>
      stripComments rest .lineComment acc
    | '/' :: '*' :: rest, .normal =>
      stripComments rest .blockComment acc
    | c :: rest, .normal =>
      stripComments rest .normal (c :: acc)
  let isWs (c : Char) : Bool := c == ' ' || c == '\t' || c == '\n' || c == '\r'
  let rec splitTokens (cs : List Char) (cur : List Char) (acc : List String) : List String :=
    match cs with
    | [] =>
      let acc' := if cur.isEmpty then acc else (String.ofList cur.reverse) :: acc
      acc'.reverse
    | c :: rest =>
      if isWs c then
        let acc' := if cur.isEmpty then acc else (String.ofList cur.reverse) :: acc
        splitTokens rest [] acc'
      else
        splitTokens rest (c :: cur) acc
  splitTokens (stripComments content.toList .normal []) [] []

/-- 解析 `@<hex_addr>` 显式地址跳转标记中的十六进制自然数地址。 -/
def parseHexNat (s : String) : Nat :=
  s.toList.foldl (fun acc c =>
    if '0' ≤ c && c ≤ '9' then acc * 16 + (c.toNat - '0'.toNat)
    else if 'a' ≤ c && c ≤ 'f' then acc * 16 + (10 + c.toNat - 'a'.toNat)
    else if 'A' ≤ c && c ≤ 'F' then acc * 16 + (10 + c.toNat - 'A'.toNat)
    else if c == '_' then acc
    else acc) 0

/-- 通用词元流写入引擎：支持 `@addr` 跳转与 `[startAddr, endAddr]` 地址边界裁剪，未覆盖槽位保留 `baseMem`。 -/
def applyTokens {depth dataW : Nat} {s : Signedness}
    (parseWord : String → VVal s dataW)
    (tokens : List String)
    (baseMem : RegMem depth dataW s)
    (startAddr : Nat := 0)
    (endAddrOpt : Option Nat := none) : RegMem depth dataW s :=
  let inBounds (addr : Nat) : Bool :=
    addr < depth &&
    startAddr ≤ addr &&
    match endAddrOpt with
    | some hi => addr ≤ hi
    | none    => true
  let step (st : Nat × RegMem depth dataW s) (tok : String) : Nat × RegMem depth dataW s :=
    let (curAddr, mem) := st
    match tok.toList with
    | '@' :: addrChars =>
      (parseHexNat (String.ofList addrChars), mem)
    | _ =>
      let word := parseWord tok
      let mem' : RegMem depth dataW s :=
        if inBounds curAddr then
          fun i => if i == curAddr then word else mem i
        else mem
      (curAddr + 1, mem')
  (tokens.foldl step (startAddr, baseMem)).2

end ReadMemParser

/-- 纯函数版 `$readmemh`（对照 `$readmemh("rom.hex", mem [, start_addr [, finish_addr]]);`）：
    支持四态十六进制数据（含 `x`/`z`/`_`）、`//` 与 `/* */` 注释以及 `@hex_addr` 地址定位；
    未被镜像写入的地址保持 `baseMem` 原值（默认全 `'bx`，与 `iverilog` 未初始化槽位一致）。 -/
def sys_readmemh (depth dataW : Nat) (s : Signedness := .unsigned)
    (hexContent : String)
    (baseMem : RegMem depth dataW s := HasInitX.initX)
    (startAddr : Nat := 0)
    (endAddrOpt : Option Nat := none) : RegMem depth dataW s :=
  ReadMemParser.applyTokens
    (fun tok => VVal.ofHexStr dataW tok s)
    (ReadMemParser.tokenize hexContent)
    baseMem startAddr endAddrOpt

/-- 纯函数版 `$readmemb`（对照 `$readmemb("mask.bin", mem [, start_addr [, finish_addr]]);`）：
    支持四态二进制数据（`0/1/x/z/?/_`）、注释与 `@hex_addr` 地址定位。 -/
def sys_readmemb (depth dataW : Nat) (s : Signedness := .unsigned)
    (binContent : String)
    (baseMem : RegMem depth dataW s := HasInitX.initX)
    (startAddr : Nat := 0)
    (endAddrOpt : Option Nat := none) : RegMem depth dataW s :=
  ReadMemParser.applyTokens
    (fun tok => ⟨FourVec.ofBinStr dataW tok⟩)
    (ReadMemParser.tokenize binContent)
    baseMem startAddr endAddrOpt

/-! ### 5. 波形转储与确定性伪随机激励系统调用（`$dumpfile` / `$dumpvars` / `$random`） -/

/-- `$dumpfile` 在功能与证明层作为零开销空事件，波形采集交由 `Signal.renderWaveTable` 处理。 -/
@[simp] def sys_dumpfile (_filename : String) : SysTrace := SysTrace.empty

/-- `$dumpvars` 在功能与证明层作为零开销空事件。 -/
@[simp] def sys_dumpvars (_level : Nat := 0) (_scope : String := "") : SysTrace := SysTrace.empty

/-- 确定性 32 位有符号伪随机步进函数（xorshift32，供可复现 Testbench `$random` 激励建模使用）。 -/
def sys_random_next (seed : BitVec 32) : BitVec 32 :=
  let s0 := if seed == 0#32 then 0x9E3779B9#32 else seed
  let s1 := s0 ^^^ (s0 <<< 13)
  let s2 := s1 ^^^ (s1 >>> 17)
  s2 ^^^ (s2 <<< 5)

/-- 给定初始种子生成逐拍推进的确定性 `$random` 32 位有符号 `integer` 信号流。 -/
def sys_random_stream (seed : BitVec 32 := 1#32) : Signal integer :=
  let rec stateAt : Nat → BitVec 32
    | 0     => sys_random_next seed
    | t + 1 => sys_random_next (stateAt t)
  fun t => VVal.ofBV (stateAt t)

end Verilog05
