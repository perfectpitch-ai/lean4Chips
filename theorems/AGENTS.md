# `./theorems/` — PPTV2L 跨模块可复用通用硬件定理库（Lake 目标 `Verilog05Theorems`）

本目录存放**与具体芯片模块名完全解耦**、面向全芯片自底向上验证复用的通用硬件/算术/数据结构定理（全部要求达到纯内核 **`C3` 信任等级**、零 `sorry`）。

上级入口：[`../AGENTS.md`](../AGENTS.md) | 顶层构建配置：[`../lakefile.toml`](../lakefile.toml) | 工作流规范：[`../.knowledge/framework/06-four-stage-parallel-workflow.md`](../.knowledge/framework/06-four-stage-parallel-workflow.md)

---

## 1. 使用与沉淀协议（智能体必读）

1. **先查后证**：Prover-LLM 在编写任何 `lean_proof/<Mod>_Proof.lean` 时，**必须先查阅本 `AGENTS.md` 定理索引表**；凡已有通用定理覆盖的结构（如 `generateFold` 多通道 `+:` 切片读写、分块算术闭合、环形指针守恒等），直接 `import Theorems_<Category>` 一行调用，避免重复造归纳轮子。
2. **去模块名沉淀**：在攻坚新模块证明时，若提炼出不依赖该模块私有名称、可在同类电路中复用的通用数学/算子引理，应将其剥离具体模块名后归入本目录对应主题文件（命名规范 `Theorems_<Topic>.lean`），并同步更新下方索引表与 [`../lakefile.toml`](../lakefile.toml)。

---

## 2. 已收录通用定理清单

| 文件 (`import` 名) | 核心定理 | 适用 RTL 结构触发特征 | 提供的结论 |
| :--- | :--- | :--- | :--- |
| [`./Theorems_BitSlice.lean`](./Theorems_BitSlice.lean)<br>(`import Theorems_BitSlice`) | `slice_updateSlice_same`<br>`slice_updateSlice_disjoint`<br>`slice_preserves_isTwoState`<br>**`generateFold_lane_readback`** | `generate for (i = 0; i < N; i = i + 1)` 或静态循环配合 `[i*W +: W]` 对宽总线执行逐通道无重叠切片写入（SIMD 向量运算、字节掩码、交叉路由矩阵） | 对任意符号通道数 `N`、单通道位宽 `ELEM_W` 与任意单通道函数 `laneFn`，读取第 `k < N` 通道 `VVal.slice (k * ELEM_W) ELEM_W` 直接一步化简为 `laneFn k`，且二值输入切片自动保持 `isTwoState = true`。 |
