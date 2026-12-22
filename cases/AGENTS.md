# `./cases/` — PPTV2L 基准测试与验证用例库

本目录用于存放 `PPTV2L` 各研发阶段的黄金基准测试用例与参考翻译产物，服务于语义底座核验（见 [`../plans.md`](../plans.md) Phase 0 & Phase 6）以及后续自动化翻译器的回归测试。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引与职责边界

| 子目录 | 入口文件 | 作用与收录内容 |
| :--- | :--- | :--- |
| [`./verilog/`](./verilog/) | [`./verilog/AGENTS.md`](./verilog/AGENTS.md) | **Phase 0 开源可综合黄金 Verilog 用例集**：存放 10 个源自工业级/流片级开源项目（`olofk/serv`、`alexforencich/verilog-axis`、`alexforencich/verilog-uart`）、单文件零外部依赖即可综合、已通过 `iverilog -g2005 -Wall` 零警告校验的 `.v` 模块（61–164 行）。 |

*(注：后续在 Phase 6 生成对应的 Lean 4 黄金参考代码与测试激励时，可在本目录下新建如 `./lean_ref/` 等子目录，并按规范同步创建其 `AGENTS.md` 并登记于此。)*
