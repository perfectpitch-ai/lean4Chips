# 过程块纯函数化规约算法与端到端验证范例

本文件规定如何把 Verilog-2005 的并发连续赋值（`assign`）、命令式组合块（`always @(*)`）和边沿触发时序块（`always @(posedge clk ...)`）系统性地降级为纯函数式 Lean 4 代码，并给出完整的端到端对照基准。

---

## 1. 组合过程块（`always @(*)`）的命令式 → 纯函数 SSA 转换算法

Verilog 的 `always @(*)` 内部允许按顺序对同一变量多次阻塞赋值（`=`）、局部切片覆写（如先写 `out = 8'h00;` 再在 `if (en) out[3:0] = low_nib;`）以及静态有界 `for` 循环。在纯函数式的 Lean 4 中，采用**带条件合并的静态单赋值转换（Symbolic Execution / SSA Lowering）**：

### 步骤 1：静态循环展开与函数内联
- 将所有编译期界限确定的 `for (i = 0; i < N; i = i + 1)` 按迭代次数展开为顺序语句序列；
- 将纯组合 `function` 调用（无全局副作用）转换为独立的 Lean 4 辅助纯函数或按参数实例化内联。

### 步骤 2：环境映射状态变换 `Env : VarId → LeanExpr`
将每条过程语句视作从旧符号环境 `env` 到新符号环境 `env'` 的纯状态变换器：

1. **整变量阻塞赋值 `v = rhs;`**
   - 在当前环境 `env` 下翻译 `rhs`（所有读取的变量 `u` 替换为 `env[u]`），发射绑定 `let v_k : BitVec W := <rhs_in_env>`，并更新 `env'[v] := v_k`。
2. **局部切片阻塞赋值（Partial LHS Update，流片代码极常见！）**
   - **常量区间覆写 `v[hi : lo] = rhs;`**（设 `v` 总宽 $W$，$w_{\text{slice}} = hi - lo + 1$）：
     利用拼接或掩码在旧值 `v_old = env[v]` 上精准替换中间段：
     - 当 $hi = W - 1$ 且 $lo > 0$：`rhs_aligned ++ v_old.extractLsb' 0 lo`
     - 当 $hi < W - 1$ 且 $lo = 0$：`v_old.extractLsb' (hi + 1) (W - 1 - hi) ++ rhs_aligned`
     - 当 $0 < lo \le hi < W - 1$：`v_old.extractLsb' (hi + 1) (W - 1 - hi) ++ rhs_aligned ++ v_old.extractLsb' 0 lo`
   - **动态单比特或动态 `+:` 切片覆写 `v[idx +: Ws] = rhs;`**（通用位掩码更新公式，100% 适配 `bv_decide`）：
     ```lean
     let shamt   : BitVec W := idx.zeroExtend W
     let clrMask : BitVec W := ~~~(((BitVec.allOnes Ws).zeroExtend W) <<< shamt)
     let setBits : BitVec W := (rhs_aligned.zeroExtend W) <<< shamt
     let v_next  : BitVec W := (v_old &&& clrMask) ||| setBits
     ```
   - **拼接左值赋值 `{a, b} = rhs;`**（设 `a` 宽 $W_a$，`b` 宽 $W_b$，`rhs` 对齐到 $W_a + W_b$ 为 `tmp`）：
     拆解为两条同步更新：`b := tmp.extractLsb' 0 Wb` 与 `a := tmp.extractLsb' Wb Wa`。
3. **条件分支 `if (cond) stmt_T else stmt_F`**
   - 分别以当前 `env` 为起点递归转换两个分支，得到 `env_T` 和 `env_F`。
   - 对所有在任一分支中被修改过的变量 `v`，生成 Φ 合并节点：
     `let v_join := if cond_bool then env_T[v] else env_F[v]`。
   - **完备性（无 Latch）检查**：在过程块入口，被该组合块驱动的所有输出变量标记为 `⊥`（未初始化）。若整个块走完后某输出变量在某条路径上仍引用了 `⊥`，立即报告 `InferredLatchError`！
4. **多路分支 `case (sel)` / `casez (sel)`**
   - 先按 `IEEE 1364-2005` Section 9.5 将 `sel` 与所有分支标签对齐到公共宽度 `W_case` 和公共符号性 `S_case`，再按自上而下顺序降级为嵌套的 `if-else` 链（`casez` 的含 `?`/`z` 常量标签降级为 `(sel_aligned &&& mask) == pattern`）。

---

## 2. 模块级组合依赖图（DAG）拓扑排序

一个模块内通常同时包含数十条 `assign` 语句、多个 `always @(*)` 块和若干子模块组合连接：
1. 将每条 `assign` 和每个无环 `always @(*)` 视作超图节点（记录其 `Reads` 信号集合与 `Writes` 信号集合）；
2. **注意**：寄存器变量 `r ∈ State` 在组合图中的**当前值读取 `s.r` 是图的源点（Source）**，而在时序块中计算的**下一拍值 `next_r` 是图的汇点（Sink）**——时钟边界天然切断了反馈环！
3. 对组合依赖图执行 **Kahn 算法 / DFS 拓扑排序**：
   - 若检测到环路：定位并输出精确环路信号链（若属于位级不相交的向量假环，如 `assign b[0] = a; assign b[1] = b[0];`，前端可按位切片分裂节点消解假环；若是真组合反馈环则拒绝翻译）。
   - 按拓扑序依次发射 `let` 绑定，保证生成的 Lean 4 `eval` 函数中每个标识符均先定义后使用，无需任何递归。

---

## 3. 时序过程块（`always @(posedge clk ...)`）规约规则

对于每个时序 `always` 块：
1. 块内所有寄存器读取均绑定到旧状态 `s.<reg>`，所有组合线网读取绑定到上述组合 DAG 已求出的 `let` 变量；
2. 若时序块内所有赋值均为标准非阻塞赋值 `<=`（且同一路径上对同一寄存器的多次 `<=` 按 Verilog NBA 队列“最后一次排队的更新覆盖前一次”语义保留最后一次有效写入），则该块亦可直接用与组合块相同的条件分支合并算法，以 `env_init[r] := s.r`（未命中赋值分支自动保持原寄存器值 `s.r`——这在时序块中是合法的时钟使能保持 Register Hold，而非意外 Latch！）计算出每个寄存器的 `next_<reg>`！
3. 若块内含有局部临时循环索引（如 `integer i` 用 `=`），在静态展开循环后消去临时变量，不允许对跨周期寄存器混用 `=` 与 `<=`。

---

## 4. 端到端标准基准范例（Verilog-2005 → Lean 4 模型 + 形式化定理证明）

### 4.1 输入：参数化带饱和与同步加载的可流片风格 Verilog-2005 RTL
```verilog
`default_nettype none

module sat_counter #(
    parameter WIDTH = 8
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             en,
    input  wire             load,
    input  wire [WIDTH-1:0] load_val,
    input  wire [WIDTH-1:0] limit,
    output wire [WIDTH-1:0] count_o,
    output wire             at_limit_o
);
    reg [WIDTH-1:0] cnt_q;
    reg [WIDTH-1:0] cnt_d;

    // 组合逻辑：计算饱和标志与下一拍计数值
    assign at_limit_o = (cnt_q >= limit);
    assign count_o    = cnt_q;

    always @(*) begin
        cnt_d = cnt_q;
        if (load) begin
            cnt_d = load_val;
        end else if (en) begin
            if (!at_limit_o)
                cnt_d = cnt_q + {{(WIDTH-1){1'b0}}, 1'b1};
            else
                cnt_d = limit;
        end
    end

    // 时序逻辑：异步低有效复位（同步周期采样视角）
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            cnt_q <= {WIDTH{1'b0}};
        else
            cnt_q <= cnt_d;
    end
endmodule
```

### 4.2 输出：`PPTV2L` 生成的标准 Lean 4 模型（以 Elaboration 参数 `WIDTH = 8` 为例）
```lean
import Std.Tactic.BVDecide

namespace SatCounter8

@[ext]
structure Inputs where
  rst_n    : BitVec 1
  en       : BitVec 1
  load     : BitVec 1
  load_val : BitVec 8
  limit    : BitVec 8
  deriving DecidableEq, Repr, Inhabited

@[ext]
structure State where
  cnt_q : BitVec 8
  deriving DecidableEq, Repr, Inhabited

@[ext]
structure Outputs where
  count_o    : BitVec 8
  at_limit_o : BitVec 1
  deriving DecidableEq, Repr, Inhabited

@[simp]
def eval (s : State) (inp : Inputs) : State × Outputs :=
  -- 拓扑序组合信号求值
  let at_limit_o : BitVec 1 := BitVec.ofBool (inp.limit.ule s.cnt_q)
  let count_o    : BitVec 8 := s.cnt_q
  let cnt_d_0    : BitVec 8 := s.cnt_q
  let cnt_d      : BitVec 8 :=
    if inp.load != 0#1 then
      inp.load_val
    else if inp.en != 0#1 then
      if !(at_limit_o != 0#1) then
        s.cnt_q + 1#8          -- `{{7{1'b0}}, 1'b1}` 经 Elaboration 常量折叠为 `1#8`
      else
        inp.limit
    else
      cnt_d_0
  -- 时序状态更新 (NBA)
  let next_cnt_q : BitVec 8 :=
    if !(inp.rst_n != 0#1) then
      0#8                      -- `{8{1'b0}}` 经 Elaboration 常量折叠为 `0#8`
    else
      cnt_d
  ({ cnt_q := next_cnt_q }, { count_o := count_o, at_limit_o := at_limit_o })

@[simp]
def outputs (s : State) (inp : Inputs) : Outputs := (eval s inp).2

@[simp]
def step (s : State) (inp : Inputs) : State := (eval s inp).1

-- ============================================================
-- 下游验证示例定理：完全由 `bv_decide` 自动闭合！
-- ============================================================

/-- 定理 1（复位确定性）：无论芯片上电初态 `s` 为何值，只要 `rst_n = 0`，下一拍必清零。 -/
theorem reset_clears_counter (s : State) (inp : Inputs) (hrst : inp.rst_n = 0#1) :
    (step s inp).cnt_q = 0#8 := by
  rcases s with ⟨cnt_q⟩
  rcases inp with ⟨rst_n, en, load, load_val, limit⟩
  simp only [step, eval] at *
  bv_decide

/-- 定理 2（饱和安全归纳不变式）：
    在非加载周期（`load = 0`）且上限 `limit` 保持稳定时，
    若当前计数值 `cnt_q ≤ limit`（无符号），则无论 `rst_n` 和 `en` 如何翻转，
    下一拍计数值依然严格不超过 `limit`，且绝不会发生 `0xFF + 1 -> 0x00` 的算术溢出回绕！ -/
theorem saturation_invariant
    (s : State) (inp : Inputs)
    (h_inv   : s.cnt_q.ule inp.limit = true)
    (h_nload : inp.load = 0#1) :
    ((step s inp).cnt_q).ule inp.limit = true := by
  rcases s with ⟨cnt_q⟩
  rcases inp with ⟨rst_n, en, load, load_val, limit⟩
  simp only [step, eval] at *
  bv_decide

end SatCounter8
```

注意观察上述定理 2：哪怕当 `limit = 0xFF#8` 且 `cnt_q = 0xFF#8` 时，`!at_limit_o` 分支在硬件上被门控阻断，不会触发 `0xFF + 1 = 0x00` 回绕（即使回绕 `0x00 ≤ 0xFF` 也成立，而当 `limit = 0xFE#8, cnt_q = 0xFE#8` 时若无饱和保护加 1 就会变成 `0xFF > 0xFE` 违背不变式！），`bv_decide` 能在毫秒级内穷尽所有 $2^{27}$ 种输入与状态位组合给出经过机器核验的数学证明。
