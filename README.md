# LeanHardware Stage 1 Visual Workbench (`Lean4DV`)

复现论文 **LeanHardware: Bringing Formal Assurance to Vibe Hardware Development from Intent to RTL via Lean 4** 的 **Stage 1（Specification Formalization & Intent Clarification）** 双栏可视化交互工作台。

## 核心功能

- **双栏联动界面**：
  - **左侧（Spec 面板）**：展示当前版本自然语言 Spec ($N_k$)，自动高亮与右侧诊断问题对应的原文片段（双向点击定位），支持与上一轮 / 原始 $N_0$ 的 **修订 Diff 对比**、在线编辑、本地 `.md/.txt` 导入及导出澄清版 Spec / 冻结 `LeanSpec`。
  - **右侧（Lean 4 形式化与问答面板）**：
    1. **诊断与澄清问答**：展示大模型基于 Lean 4 执行定位出的三类规格问题（`Ambiguity` 歧义 / `Incompleteness` 缺失 / `Contradiction` 矛盾 / 逻辑 Bug）、基于真实 `#eval` 轨迹绘制的 **周期级数字波形对比图**，以及面向设计者的交互式问答卡片（快捷选项 + 自由输入）。
    2. **Lean 4 建模**：查看每轮生成的候选 `LeanSpec` ($S^{(1)}, S^{(2)}, \dots$) 与诊断脚本 `Diagnosis.lean`，支持直接在浏览器里修改 Lean 代码并调用本地真实 `lean` 编译器实时检查与执行 `#eval`。
    3. **一致性证明**：从澄清后的 Spec 提炼功能定理并在 Lean 4 内核中完成无 `sorry` 证明，同时构造事务级抽象 $S_T$ 并验证精化关系 $S_C \sqsubseteq S_T$。
- **顶部迭代时间轴**：可视化呈现 `N₀ → Round 1 → Round 2 → ... → 一致性证明 & 冻结`，支持点击回看任意历史轮次的 Spec、波形、Lean 代码与问答记录。
- **双驱动模式**：
  - **LLM API 模式**：在右上角「设置」中填入任意 OpenAI 兼容接口（OpenAI / DeepSeek / OpenRouter / Gemini / 本地 Ollama），后端自动执行 Formalize → Lean 4 编译修复与 `#eval` → 提问 → Revise → Consistency Proof 全流程。
  - **Agent 协作模式**：无需配置 API Key！在界面提交 Spec 或回答问题后，任务会自动写入 `sessions/<id>/PENDING_AGENT_TASK.md`，由你的本地 AI Agent 运行 Lean 4 并推送到 `POST /api/sessions/<id>/agent-push`（或直接编辑 `session.json`），浏览器通过 SSE 自动实时刷新。

## 快速启动

```bash
# 安装依赖
npm install

# 生产模式启动（内置构建好的前端，访问 http://127.0.0.1:3847）
npm run build
npm start

# 或开发热更新模式（前端 http://127.0.0.1:5173，后端 http://127.0.0.1:3847）
npm run dev

# 打包为 Windows 桌面独立可执行程序（与 Nocturne 相同的 Electron + NSIS 架构）
npm run dist:win
# 产物位置：
#   release/win-unpacked/LeanHardware.exe     （免安装便携版，双击即开）
#   release/LeanHardware Setup 1.0.0.exe      （标准 Windows 安装包，自动创建桌面快捷方式）
```
