/-
  Verilog05.Prelude
  `Verilog05` 语义底座一站式总导出入口（完整覆盖 Phase 1–5 全部底座能力）：
  上层电路模型或验证文件只需编写：
    `import Verilog05.Prelude`
    `open Verilog05`
  即可同时获得：
  1. 四态数据类型与全套运算符（`Logic4`、`FourVec`、`VVal`、`integer`、`genvar`、`parameter`、`localparam`、`clog2`）
  2. 原名信号类型（`wire`、`uwire`、`tri`、`reg`）与波形表采样器
  3. 组合逻辑（`assign`、`always_star`/`always_comb`、`vif`、`vcase`、`vcasez`、`vfor`、`generateFor`、`triBus`）
  4. 时序逻辑（`always_posedge`、`always_posedge_rst`/`rstn`、`RegMem` 及归纳不变式定理）
  5. 高可读 Verilog 风格记号与 `[hi:lo]` 切片（`==ᵥ`, `<ᵥ`, `&&ᵥ`, `>>>ᵥ`, `c ?ᵥ t : f`, `repBit`, `sliceHiLo`）
  6. 一键四态硬件自动证明策略 `v05_decide`
  7. 模块抽象、层次化子模块嵌套与端口连接适配器（`VModule`、`MooreModule`、`portConn`、`UnpackedArray`）
-/
import Verilog05.Basic
import Verilog05.Signal
import Verilog05.Logic
import Verilog05.Syntax
import Verilog05.Tactic
import Verilog05.Module
import Verilog05.ParamGen
