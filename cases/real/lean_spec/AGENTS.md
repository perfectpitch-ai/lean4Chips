# `./cases/real/lean_spec/` — 真实开源 RTL 纯规格定义目录（`RealSpec`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "RealSpec"` 的源码根，平铺存放全部 10 个真实开源模块的纯外部引脚黑盒规格（仅导入 `<Mod>_Ports`，与 `RealRtl` 零依赖并行编译，统一暴露 `valid_params`、`assume_env`、`spec`）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件与规格要点清单

1. [`SyncReset_Spec.lean`](./SyncReset_Spec.lean)：异步高有效当拍立即置位 + 两级移位同步释放时序规格。
2. [`ServAligner_Spec.lean`](./ServAligner_Spec.lean)：32 位字对齐单拍直通 + 16 位半字非对齐跨字三拍拼接重组规格。
3. [`ServAlu_Spec.lean`](./ServAlu_Spec.lean)：覆盖 `W = 1` 与 `W = 4` 双位宽的 4 模式布尔运算 + 预装借位两拍相等/无符号/有符号比较规格。
4. [`PriorityEncoder_Spec.lean`](./PriorityEncoder_Spec.lean)：覆盖 `WIDTH ∈ {4, 8}` × `LSB_HIGH_PRIORITY ∈ {false, true}` 四种树配置的非零判定、独热输出与最高/最低有效位命中规格。
5. [`ServBufreg_Spec.lean`](./ServBufreg_Spec.lean)：`W ∈ {1, 4}` 全周期字地址对齐不变式 + `W = 4` 半字节算术/逻辑右移推进与动态 `+:` 抽头对齐规格。
6. [`AxisFrameLen_Spec.lean`](./AxisFrameLen_Spec.lean)：跨 4 拍多字节帧长度在线统计、单拍有效脉冲输出与次拍自动归零规格。
7. [`UartTx_Spec.lean`](./UartTx_Spec.lean)：同步复位空闲、AXI4-Stream `tvalid/tready` 握手及起始位低电平发射时序规格。
8. [`UartRx_Spec.lean`](./UartRx_Spec.lean)：同步复位状态清零与串行线起始位下降沿过采样触发 `busy` 时序规格。
9. [`AxisCrosspoint_Spec.lean`](./AxisCrosspoint_Spec.lean)：两拍流水线 `t ↦ t + 2` 对任意主通道 `∀ m < p.M_COUNT` 的交叉开关精确路由规格。
10. [`ServCsr_Spec.lean`](./ServCsr_Spec.lean)：`W ∈ {1, 4}` 原子读-改-写四模式 CSR ALU + `W = 1` 跨 4 拍写 `MIE` → Trap 压栈关中断 → `MRET` 弹栈恢复黑盒特权协议规格。
