/-
  MinVecMaxMerge_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/minimal/rtl/min_vec_max_merge.v` 模块头部声明。

  职责边界：
  - 统一在 `namespace MinVecMaxMerge` 下定义标准名 `Params`、`InputPorts`、`OutputPorts`；
  - 作为 `MinVecMaxMerge_Rtl` 与 `MinVecMaxMerge_Spec` 的唯一公共依赖，使 RTL 翻译与 SPEC 编写可 100% 并行推进。
-/
import Verilog05.Prelude

open Verilog05

namespace MinVecMaxMerge

/-- 模块构造参数束（对应 `parameter N = 4, ELEM_W = 8`）。 -/
structure Params where
  N      : parameter := 4
  ELEM_W : parameter := 8

/-- 模块输入端口束（对应 `input wire [N*ELEM_W-1:0] v1, v2`）。 -/
structure InputPorts (p : Params := {}) where
  v1 : wire (p.N * p.ELEM_W)
  v2 : wire (p.N * p.ELEM_W)

/-- 模块输出端口束（对应 `output wire [N*ELEM_W-1:0] v3`）。 -/
structure OutputPorts (p : Params := {}) where
  v3 : wire (p.N * p.ELEM_W)

end MinVecMaxMerge
