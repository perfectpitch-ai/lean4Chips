/-
  SyntaxTests.Ns02SimOnlyLutIp
  对应 `cases/nonsynth/verilog/ns02_sim_only_lut_ip.v` 的 Lean 4 建模与两类黑箱 IP 实证：

  1. **仅提供不可综合行为级仿真 `.v` 版本的 IP**：
     使用 `sys_readmemh`（含注释、`@04` 地址跳转与四态 `fx` 字）、`sys_readmemb`、`resolveInit`（对比 `simInitial` 与 `asicX`）、
     `specifyBlock` 及 `$write` + `$display` 四态 `X` 读取告警，与 `iverilog -g2005` 输出逐项 `#guard` 对齐。
  2. **完全无源码的纯黑箱 IP**：
     不预写任何死板的 SRAM/加密模板，而是演示任何无源码黑箱均直接表示为遵守 `Verilog05` 端口签名的 `Module` / `BlackBoxSpec`
     （缺省仿真吐 `'bx`，形式化证明走带 `realizable` 非空真见证的全称量化组合推理）。
-/
import Verilog05.NonSynth

namespace SyntaxTests

open Verilog05

/-! ### 1. 仅提供仿真版 `.v` 的 LUT IP 翻译与 `iverilog` 逐拍对拍 -/

/-- 与 `cases/nonsynth/verilog/lut_rom.hex` 完全一致的 `$readmemh` 原始镜像文本。 -/
def ns02RomHexImage : String :=
  "// ROM hex image for NS02 behavioral LUT IP ($readmemh test)\n" ++
  "12 34 /* block comment */ 56\n" ++
  "@04\n" ++
  "a0 fx\n"

/-- 与 `cases/nonsynth/verilog/lut_mask.bin` 完全一致的 `$readmemb` 原始镜像文本。 -/
def ns02MaskBinImage : String :=
  "// Binary mask image for NS02 behavioral LUT IP ($readmemb test)\n" ++
  "0000_1111\n" ++
  "1111_0000\n" ++
  "0101_0101\n" ++
  "@04\n" ++
  "0000_1111\n" ++
  "0000_0000\n"

structure Ns02In where
  rd_en   : wire 1
  rd_addr : wire 3

structure Ns02Out where
  boot_tag     : reg 8
  comb_preview : wire 8
  rd_data      : reg 8

/-- 翻译 `ns02_sim_only_lut_ip.v`（支持切换 `InitMode` 观察仿真初值 `8'ha5` 与 ASIC 上电 `'bx` 的差异）。 -/
def ns02_sim_only_lut_ip (mode : InitMode := .simInitial) (inp : Ns02In) : Ns02Out × SysTrace :=
  -- 对照 [I1]: `initial begin boot_tag = 8'ha5; $readmemh(...); $readmemb(...); end`
  let romInit  : RegMem 8 8 .unsigned := sys_readmemh 8 8 .unsigned ns02RomHexImage
  let maskInit : RegMem 8 8 .unsigned := sys_readmemb 8 8 .unsigned ns02MaskBinImage
  let boot_tag : reg 8 := Signal.const (resolveInit mode (0xa5 : VVal .unsigned 8))
  -- 对照 [C1] & [P1]: 组合查表异或与 `specify (rd_addr *> comb_preview) = 2; endspecify`
  let raw_preview : wire 8 := fun t =>
    (romInit.read (inp.rd_addr t)) ^^^ (maskInit.read (inp.rd_addr t))
  let comb_preview : wire 8 := specifyBlock "(rd_addr *> comb_preview) = 2" (assign raw_preview)
  -- 对照 [S1]: `if (rd_en) rd_data <= #1 comb_preview;`
  let rd_data : reg 8 := always_posedge fun t prev =>
    vif (inp.rd_en t) (stripNbaDelay 1 (comb_preview t)) prev
  -- 对照 `if ((^comb_preview) === 1'bx) begin $write(...); $display(...); end`
  let hasX : wire 1 := fun t =>
    VVal.caseEq (comb_preview t).redXor (VVal.ofBinStr 1 "x")
  let warnCond : wire 1 := Signal.land inp.rd_en hasX
  let trace : SysTrace := SysTrace.merge [
    sys_write_if warnCond (fun t => s!"[NS02 WARN] addr={(inp.rd_addr t).fmtDec} "),
    sys_display_if warnCond (fun t =>
      s!"yielded X data={(comb_preview t).fmtHex} (bin={(comb_preview t).fmtBin})")
  ]
  ({ boot_tag := boot_tag, comb_preview := comb_preview, rd_data := rd_data }, trace)

/-- 复现 `tb_ns01_ns02.v` 中对地址 `0, 2, 3, 4, 5` 的连续读取序列并逐项核对 `iverilog` 结果。 -/
def ns02Stim : Ns02In where
  rd_en   := Signal.ofList 0 [1, 1, 1, 1, 1]
  rd_addr := Signal.ofList 0 [0, 2, 3, 4, 5]

#guard
  let (outSim, trSim) := ns02_sim_only_lut_ip .simInitial ns02Stim
  let (outAsic, _)    := ns02_sim_only_lut_ip .asicX ns02Stim
  let expectedWarn :=
    "[NS02 WARN] addr=3 yielded X data=xx (bin=xxxxxxxx)\n" ++
    "[NS02 WARN] addr=5 yielded X data=fx (bin=1111xxxx)\n"
  -- 1. 核对 `simInitial` 模式下 `boot_tag = a5`，而在 `asicX` 模式下未复位标量 `boot_tag = xx`
  (outSim.boot_tag 0).fmtHex == "a5" &&
  (outAsic.boot_tag 0).fmtHex == "xx" &&
  -- 2. 核对 5 次寄存读取输出（分别在下一拍 `t = 1..5` 采出）：`1d`, `03`, `xx`, `af`, `fx`（与 `iverilog` 100% 一致！）
  (outSim.rd_data 1).fmtHex == "1d" &&
  (outSim.rd_data 2).fmtHex == "03" &&
  (outSim.rd_data 3).fmtHex == "xx" &&
  (outSim.rd_data 4).fmtHex == "af" &&
  (outSim.rd_data 5).fmtHex == "fx" &&
  -- 3. 核对 `$write` + `$display` 拼接出的两行四态告警日志与 `iverilog` 逐字一致
  SysTrace.renderConsole 5 trSim == expectedWarn

#eval SysTrace.renderConsole 5 (ns02_sim_only_lut_ip .simInitial ns02Stim).2

/-! ### 2. 完全无源码纯黑箱 IP 的 `Verilog05` 承接与组合证明演示（无需预置硬核模板） -/

/-- 假设芯片中有一个无源码第三方单拍掩码黑箱 IP：仅知其端口定义 `MaskIpIn` / `MaskIpOut`。 -/
structure MaskIpIn where
  en      : wire 1
  payload : wire 8

structure MaskIpOut where
  valid   : wire 1
  masked  : wire 8

instance : HasInitSignalX MaskIpOut where
  initSignalX := { valid := HasInitSignalX.initSignalX, masked := HasInitSignalX.initSignalX }

/-- 无源码黑箱在未填充具体实现时的缺省可编译桩（所有输出恒吐 `'bx`）。 -/
def mask_ip_stub : Module MaskIpIn MaskIpOut :=
  blackBoxStubModule MaskIpIn MaskIpOut

#guard ((mask_ip_stub { en := 1, payload := 0x42 }).masked 0).fmtHex == "xx"

/-- 由验证工程师或 LLM 按数据手册为该无源码 IP 编写的 `Verilog05` 规格契约（附 `realizable` 见证）：
    承诺只要调用方传入二值 `en` 与 `payload`，当 `en t = 1` 时同拍输出 `valid t = 1` 且 `masked t` 为确定二值。 -/
def maskIpSpec : BlackBoxSpec MaskIpIn MaskIpOut where
  assumeEnv inp :=
    ∀ t, (inp.en t).isTwoState = true ∧ (inp.payload t).isTwoState = true
  guaranteeIP inp out :=
    ∀ t, inp.en t = 1 → out.valid t = 1 ∧ (out.masked t).isTwoState = true
  realizable := by
    intro inp hEnv
    -- 构造最简恒等直通输出即可见证该契约绝非逻辑矛盾（非空真）
    refine ⟨{ valid := inp.en, masked := inp.payload }, ?_⟩
    intro t hen
    have hts : (inp.payload t).isTwoState = true := (hEnv t).2
    exact ⟨hen, hts⟩

/-- 父模块示例：将输入数据送入该黑箱 IP（传入任意满足契约的黑箱模块实现 `ipImpl`），在有效时回传低 4 位校验和。 -/
def parentWithBlackBox (ipImpl : Module MaskIpIn MaskIpOut) : Module MaskIpIn (wire 4) :=
  Module.mk fun inp =>
    let ipOut := Module.instantiate "u_mask_ip" ipImpl inp
    assign fun t =>
      ((ipOut.valid t) ?ᵥ (((ipOut.masked t)⟦7 : 4⟧) + ((ipOut.masked t)⟦3 : 0⟧)) : (0 : VVal .unsigned 4))

/-- 【黑箱模块化组合定理】无需黑箱源码、亦不引入任何 `C0` 命题 `axiom`：
    对**任意**满足 `maskIpSpec` 的物理硅片实现 `ipImpl`，只要父模块输入为二值且 `en t = 1`，父模块输出必为无 `'bx` 的确定二值态！ -/
theorem parent_with_blackbox_twostate_sound
    (ipImpl : Module MaskIpIn MaskIpOut)
    (inp : MaskIpIn)
    (_h_env : maskIpSpec.assumeEnv inp)
    (h_ip   : maskIpSpec.guaranteeIP inp (ipImpl inp)) :
    ∀ t, inp.en t = 1 → ((parentWithBlackBox ipImpl inp) t).isTwoState = true := by
  intro t hen
  obtain ⟨hval, hmask_ts⟩ := h_ip t hen
  dsimp [parentWithBlackBox]
  rw [hval]
  generalize hm : (ipImpl inp).masked t = mv at hmask_ts ⊢
  rcases mv with ⟨⟨v, x⟩⟩
  v05_decide

end SyntaxTests
