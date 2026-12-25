/-
  SyncReset_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/sync_reset.v`。只包含硬件 `def rtl`，不含任何规格或证明定理。
-/
import SyncReset_Ports

open Verilog05

namespace SyncReset

/-- 对照 `module sync_reset #(parameter N = 2)`：异步高有效置位、同步移位释放复位链。 -/
def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let init_ones : VVal .unsigned p.N := VVal.allOnes p.N .unsigned
    let sync_reg : reg p.N :=
      always_posedge_rst inp.rst init_ones
        (fun _ prev =>
          VVal.assignTo p.N .unsigned (prev⟦p.N - 2 : 0⟧ ++ (0 : VVal .unsigned 1)))
        init_ones
    let out : wire 1 := assign (fun t => (sync_reg t)⟦p.N - 1⟧) 1 .unsigned
    { out := out }

end SyncReset
