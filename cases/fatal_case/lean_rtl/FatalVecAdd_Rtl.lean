/-
  FatalVecAdd_Rtl
  [Step 2: 翻译器忠实生成 - 含故意植入缺陷的硬件实现]
  对照 `cases/fatal_case/rtl/fatal_vec_add.v`：
  注意这里忠实还原了 RTL 源码中的错误写法 `a - b`（而非规格要求的 `a + b`）。
  单独编译本文件时 100% 合法通过（因为减法器本身是合法电路，没有 SPEC 对照前编译器不会报错）。
-/
import FatalVecAdd_Ports

open Verilog05

namespace FatalVecAdd

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let y : reg p.W :=
      always_posedge fun t _prev =>
        (inp.rst t) ?ᵥ (0 : VVal .unsigned p.W) : ((inp.a t) - (inp.b t))
    { y := y }

end FatalVecAdd
