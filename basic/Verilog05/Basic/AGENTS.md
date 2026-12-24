# `./basic/Verilog05/Basic/` — Layer 1 四态数据类型与全量运算实现

本子目录存放 `Verilog05.Basic` 数据层的四个核心模块（均位于 `namespace Verilog05` 内）。

上级入口：[`../AGENTS.md`](../AGENTS.md) | 设计蓝图：[`../../plans.md`](../../plans.md)

---

## 模块文件索引

| 文件 | 实现状态 | 核心职责与导出符号 |
| :--- | :---: | :--- |
| [`./Logic4.lean`](./Logic4.lean) | 已完成 | **1-bit 四态原语**：定义 `Logic4`（`v0, v1, vx, vz`）、无冗余双比特双射 `toPair`/`ofPair`、IEEE 1364 单比特门级真值表与三态线网决议 `wireResolve`。 |
| [`./FourVec.lean`](./FourVec.lean) | 已完成 | **$w$-bit 双平面四态向量**：定义 `FourVec w`（`LogicVec w`）、IEEE 1364 第 3.5.1 节四态二进制字面量解析器 `ofBinStr`、扩展/截断/拼接/重复/静态切片、按位逻辑与多比特三态决议，以及与 `Logic4` 的逐位同构定理族（`getBit_*`）。 |
| [`./Ops.lean`](./Ops.lean) | 已完成 | **IEEE 1364-2005 全套四态运算**：归约（`redAnd/Nand/Or/Nor/Xor/Xnor`）、逻辑（`lnot/land/lor`）、相等与通配匹配（`veq/vne/caseEq/caseNe/casezMatch/casexMatch`）、无符号/有符号比较（`ult/ule/slt/sle/...`）、移位（`shl/ushr/sshr`）、二补数四态算术（`+`, `-`, `*`, `udiv/sdiv`, `urem/srem`，含 `X` 传染与除零产 `X`）、四态 `mux`、无符号及有符号负越界精确产 `X` 的动态 `+:`/`-:` 切片与局部覆写（`extractPlusSlice[Signed]`、`extractMinusSlice[Signed]`、`updateSlice`、`updatePlusSlice[Signed]`、`updateMinusSlice[Signed]`）。 |
| [`./VVal.lean`](./VVal.lean) | 已完成 | **符号属性包装与原名辅助类型**：定义 `Signedness`、`VVal s w`、无符号传染 `combineSign`、赋值转换 `assignTo`（含同位宽同符号恒等化简定理 `assignTo_self`）、全套上下文拉伸算术 `addCtx/subCtx/mulCtx/divCtx/remCtx`、按索引符号性自动分派的动态位选与切片读写 `bit/plusSlice/minusSlice/updatePlusSlice/updateMinusSlice/updateDynBit`、`$signed`/`$unsigned`，以及保留原名的 **`integer`**（32 位有符号四态值）、**`genvar`**、**`parameter`**、**`localparam`** 与 **`clog2`**（`$clog2`）。 |
