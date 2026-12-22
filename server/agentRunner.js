import { execFile, spawn } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, readFileSync, statSync, unlinkSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import path from 'node:path';
import { promisify } from 'node:util';
import { UPLOADS_ROOT } from './docParser.js';
import {
  findLeanExecutable,
  LEAN_LIB_DIR,
  LEANSPEC_CORE_OLEAN,
} from './leanRunner.js';
import { extractJson } from './llmEngine.js';
import { appendLog, saveSession, sessionDir } from './sessionStore.js';

const execFileAsync = promisify(execFile);

const isWin = process.platform === 'win32';

/**
 * Strip parent harness overrides (e.g. when the dev server is launched from inside
 * T3 Code / Electron / Antigravity ACP) so standalone local CLIs like `agy.exe`
 * read the user's real login keyring & default `~/.gemini` directory.
 */
function buildCleanCliEnv(extraEnv = {}) {
  const env = { ...process.env, ...extraEnv };
  for (const key of Object.keys(env)) {
    if (
      key === 'GEMINI_HOME' ||
      key === 'ELECTRON_RUN_AS_NODE' ||
      key.startsWith('AGY_ACP_') ||
      key.startsWith('ANTIGRAVITY_') ||
      key === 'SSH_CONNECTION' ||
      key === 'SSH_CLIENT' ||
      key === 'SSH_TTY'
    ) {
      delete env[key];
    }
  }
  return env;
}

function findAgyBinary() {
  if (isWin) {
    const localApp = process.env.LOCALAPPDATA || path.join(homedir(), 'AppData', 'Local');
    const defaultExe = path.join(localApp, 'agy', 'bin', 'agy.exe');
    if (existsSync(defaultExe)) return defaultExe;
    return 'agy.exe';
  }
  const homeBin = path.join(homedir(), '.local', 'bin', 'agy');
  if (existsSync(homeBin)) return homeBin;
  return 'agy';
}

export const AGENT_PRESETS = [
  {
    id: 'claude',
    name: 'Claude Code',
    bin: isWin ? 'claude.cmd' : 'claude',
    installHint: 'npm install -g @anthropic-ai/claude-code（或在下方手动指定本地 claude 可执行文件路径）',
  },
  {
    id: 'codex',
    name: 'OpenAI Codex',
    bin: isWin ? 'codex.cmd' : 'codex',
    installHint: 'npm install -g @openai/codex@latest（Windows 需确保 @openai/codex-win32-x64 已安装）',
  },
  {
    id: 'agy',
    name: 'Antigravity CLI (agy)',
    getBin: findAgyBinary,
    bin: isWin ? 'agy.exe' : 'agy',
    installHint: 'PowerShell 运行: irm https://antigravity.google/cli/install.ps1 | iex（默认安装到 %LOCALAPPDATA%\\agy\\bin\\agy.exe）',
  },
  {
    id: 'opencode',
    name: 'OpenCode',
    bin: isWin ? 'opencode.cmd' : 'opencode',
    installHint: 'npm install -g opencode-ai',
  },
];

// Active spawned child processes keyed by sessionId (supports UI cancel button)
const activeAgentProcesses = new Map();

export function hasRunningAgentProcess(sessionId) {
  return activeAgentProcesses.has(sessionId);
}

export function cancelAgentProcess(sessionId) {
  const entry = activeAgentProcesses.get(sessionId);
  if (!entry) return false;
  entry.cancelled = true;
  try {
    if (isWin && entry.proc.pid) {
      // Kill full process tree on Windows so cmd.exe + child CLI both terminate cleanly
      spawn('taskkill', ['/PID', String(entry.proc.pid), '/T', '/F'], {
        windowsHide: true,
        stdio: 'ignore',
      });
    } else {
      entry.proc.kill('SIGTERM');
    }
  } catch {
    // ignore
  }
  activeAgentProcesses.delete(sessionId);
  return true;
}

let cachedAgents = null;

async function probeCli(binPath, args = ['--version']) {
  try {
    const cmd = isWin ? 'cmd.exe' : binPath;
    const cmdArgs = isWin ? ['/d', '/s', '/c', `chcp 65001>nul && ${binPath} ${args.join(' ')}`] : args;
    const { stdout, stderr } = await execFileAsync(cmd, cmdArgs, {
      timeout: 5000,
      windowsHide: true,
      env: buildCleanCliEnv(),
    });
    const combined = `${stdout || ''}\n${stderr || ''}`.trim();
    const firstLine = combined.split(/\r?\n/).find((l) => l.trim()) || '';
    // Catch broken npm stubs / incompatible binary errors even if exit code was 0
    if (/not compatible|Missing optional dependency|is not recognized|ENOENT|不兼容|不是内部或外部命令/i.test(combined)) {
      return { available: false, version: null, error: firstLine.slice(0, 180) };
    }
    return { available: true, version: firstLine.slice(0, 64) || 'ready', error: null };
  } catch (err) {
    const raw = `${err?.stderr || ''}\n${err?.stdout || ''}\n${err?.message || ''}`.trim();
    const lines = raw.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
    const preferred =
      lines.find((l) => /^Error:/i.test(l)) ||
      lines.find((l) => /不兼容|不是内部或外部命令|not compatible|Missing optional/i.test(l)) ||
      lines.find((l) => !l.startsWith('at ') && !l.startsWith('file://') && !l.startsWith('throw ') && l !== '^') ||
      '未检测到可执行文件';
    return { available: false, version: null, error: preferred.slice(0, 180) };
  }
}

export async function detectLocalAgents({ forceRefresh = false } = {}) {
  if (cachedAgents && !forceRefresh) return cachedAgents;
  const results = await Promise.all(
    AGENT_PRESETS.map(async (p) => {
      const resolvedBin = typeof p.getBin === 'function' ? p.getBin() : p.bin;
      const probe = await probeCli(resolvedBin, ['--version']);
      let available = probe.available;
      let error = probe.error;
      // For Antigravity CLI, also check whether `agy login` has been completed
      if (p.id === 'agy' && probe.available) {
        const authProbe = await probeCli(resolvedBin, ['login', '--status']);
        if (!authProbe.available) {
          available = false;
          error = `已安装 v${probe.version}，尚未登录：请在这台 Windows 终端运行 agy login 完成 Google 登录`;
        }
      }
      return {
        id: p.id,
        name: p.name,
        binary: resolvedBin,
        available,
        version: probe.version,
        error,
        installHint: p.installHint,
      };
    })
  );
  cachedAgents = results;
  return results;
}

export function resolveActiveAgent(agentConfig = {}, detectedAgents = []) {
  const provider = agentConfig.provider || 'auto';
  if (provider === 'manual') {
    return { id: 'manual', name: '手动文件协作 (PENDING_AGENT_TASK.md)', available: true };
  }
  if (provider === 'custom') {
    const cmd = (agentConfig.customCommand || '').trim();
    return {
      id: 'custom',
      name: '自定义本地 CLI',
      binary: cmd,
      available: Boolean(cmd),
      error: cmd ? null : '尚未填写自定义命令模板',
    };
  }
  if (provider === 'auto') {
    const ready = detectedAgents.find((a) => a.available);
    if (ready) return ready;
    return detectedAgents[0] || { id: 'claude', name: 'Claude Code', available: false, error: '未检测到可用本地 Agent CLI' };
  }
  const found = detectedAgents.find((a) => a.id === provider);
  if (agentConfig.binaryPath?.trim()) {
    return {
      ...(found || { id: provider, name: provider }),
      binary: agentConfig.binaryPath.trim(),
      available: true,
      error: null,
    };
  }
  return found || { id: provider, name: provider, available: false, error: '未知 Agent 类型' };
}

/**
 * Build a complete, self-contained LeanHardware Stage 1 prompt for a local Coding Agent
 * (Claude Code / Codex / OpenCode / Antigravity / Custom CLI).
 */
export function buildAgentTaskPrompt(session, action, { roundNumber, roundDir, resultFilePath, extra = {} }) {
  const leanBin = findLeanExecutable();
  const latestRound = session.rounds?.[session.rounds.length - 1];

  // Detect existing disk artifacts from a previously interrupted run in roundDir
  let existingLeanSummary = [];
  if (roundDir && existsSync(roundDir)) {
    try {
      for (const name of readdirSync(roundDir)) {
        if (!name.endsWith('.lean')) continue;
        const fp = path.join(roundDir, name);
        const st = statSync(fp);
        if (st.isFile() && st.size > 0) {
          const lineCount = readFileSync(fp, 'utf8').split(/\r?\n/).length;
          existingLeanSummary.push(`${name} (${lineCount} lines, ${st.size} bytes)`);
        }
      }
    } catch {
      // ignore
    }
  }

  const checkpointBlock =
    existingLeanSummary.length > 0
      ? [
          ``,
          `## RESUME FROM EXISTING CHECKPOINT (IMPORTANT — DO NOT REDO FINISHED WORK!)`,
          `A previous interrupted run ALREADY produced the following Lean file(s) inside \`${roundDir}\`:`,
          ...existingLeanSummary.map((s) => `- \`${s}\``),
          `Please FIRST read and test-compile the existing file(s) above instead of rewriting everything from scratch. Keep valid parts, fix any issues or add missing systematic verification sections (\`BVCtx\`/\`BVState\`/\`bvEval\`/\`symProp_*\`), and proceed directly to writing \`${resultFilePath}\`.`,
        ]
      : [];

  const validAssets = (session.assets || []).filter((a) => a?.absPath && existsSync(a.absPath));
  const assetsBlock =
    validAssets.length > 0
      ? [
          ``,
          `## Attached Spec Figures & Waveform Diagrams (CRITICAL — MUST INSPECT!)`,
          `This Spec was imported from PDF/DOCX and contains ${validAssets.length} figure(s) / rendered page image(s) saved locally:`,
          ...validAssets.map(
            (a, idx) =>
              `- [Figure ${idx + 1}] ${a.label || a.filename}${a.page ? ` (Page ${a.page})` : ''}: \`${a.absPath}\``
          ),
          `IMPORTANT: You MUST inspect these PNG image file(s) using your file-reading / vision tool BEFORE modeling so you extract exact timing waveforms, pulse widths, bit-field diagrams, and state transitions directly from the figures instead of assuming the figures are missing!`,
        ]
      : [];

  const commonHeader = [
    `You are acting as the local Coding Agent backend for the LeanHardware Stage 1 Visual Workbench.`,
    ``,
    `## Environment`,
    `- Session ID: ${session.id}`,
    `- Working directory: ${roundDir}`,
    `- Lean 4 executable: ${leanBin}`,
    `- Precompiled LeanSpecCore library dir (set LEAN_PATH to include this): ${LEAN_LIB_DIR}`,
    `- LeanSpecCore.olean: ${LEANSPEC_CORE_OLEAN}`,
    `- Output JSON file you MUST write before finishing: ${resultFilePath}`,
    ...checkpointBlock,
    ...assetsBlock,
    ``,
    `## Current Hardware Specification (N_${session.rounds?.length || 0})`,
    `\`\`\`markdown`,
    session.currentSpec,
    `\`\`\``,
  ];

  if (action === 'formalize_and_diagnose') {
    const historyBlock =
      (session.rounds || []).length > 0
        ? [
            ``,
            `## Previously Resolved Q&A (do NOT re-ask these)`,
            ...session.rounds.flatMap((r) =>
              (r.questions || []).map((q) => `- Round ${r.roundNumber} ${q.id}: ${q.question} => ${q.answer || '(skipped)'}`)
            ),
          ]
        : [];

    return [
      ...commonHeader,
      ...historyBlock,
      ``,
      `## Task: Stage 1 Round ${roundNumber} — Relational Modeling + Mechanical Lean 4 Diagnosis`,
      `1. Decompose EVERY requirement/port/timing rule in the Spec into a \`clauseMap\`.`,
      `2. Author \`Partial.lean\` in \`${roundDir}\` importing \`LeanSpecCore\` and \`open LeanSpec\`, modeling the spec as a relation \`admits : Cfg → Ctx → Obs → Bool\` with:`,
      `   - \`c_<name> : K<name>\` candidate switches for ambiguities/potential conflicts`,
      `   - \`h_<name> : Option <T> := none\` semantic holes + \`def cfgPin_<name> : Cfg := ...\` for unspecified behaviors`,
      `   - Finite, cost-sorted \`ctxUniverse\`, \`obsUniverse\`, \`legal\`, \`ctxCost\`, \`ctxJson\`, \`ctxLean\`, \`obsJson\`, \`defaultCfg\`, \`case\`, and \`properties\``,
      `   - SYSTEMATIC VERIFICATION EXTENSIONS (HIGHLY RECOMMENDED so diagnosis does NOT rely on a small hand-picked testbench \`ctxUniverse\`):`,
      `     * Single-cycle Full-Bitwidth SAT (\`BVDiagnose.lean\`): define \`structure BVCtx\`, \`structure BVObs\` (using ONLY \`BitVec N\` / \`Bool\` fields), \`def bvLegal (c : BVCtx) : Bool\`, \`def bvAdmits (cfg : Cfg) (c : BVCtx) (o : BVObs) : Bool\`, and optional \`def bvProp_<name> (c : BVCtx) (o : BVObs) : Bool\`.`,
      `     * Multi-cycle Reachability BMC + Protocol Interleavings + Unbounded 1-Induction (\`BMCDiagnose.lean\`): for FSM/FIFO/pipeline/handshake specs, define \`structure BVState\`, \`structure BVInput\`, \`structure BVOut\` (or reuse \`BVObs\`), \`def bvInit (s : BVState) : Bool\`, \`def bvAssume (s : BVState) (inp : BVInput) : Bool\`, \`def bvStep (cfg : Cfg) (s : BVState) (inp : BVInput) (s' : BVState) (o : BVOut) : Bool\`, optional \`def bmcDepth : Nat := 4\`, \`def bvInv_<name> (s : BVState) : Bool\` (auto-checked by 1-induction for infinite cycles + BMC!), and \`def bvTraceProp_<name> (s : BVState) (inp : BVInput) (o : BVOut) : Bool\`.`,
      `     * Symbolic Algebraic / Parameterized-Width (\`SymDiagnose.lean\`): optional \`def symProp_<name> ... : Prop := ...\` (auto-proved via \`omega\` / \`grind\`).`,
      `     * Nonlinear Corner + Deep-Trace Fuzzer (\`FuzzDiagnose.lean\`): for 32x32 multiply (\`base + sid * stride\`), div/mod, CRC, define optional \`def bvEval (cfg : Cfg) (c : BVCtx) : BVObs\` and/or \`def bvInitState : BVState\` + \`def bvNext (cfg : Cfg) (s : BVState) (inp : BVInput) : BVState × BVOut\`.`,
      `   - Top-level definitions (no outer namespace!) so \`import Partial\` works directly.`,
      `3. Test-compile \`Partial.lean\` using \`${leanBin}\` with \`LEAN_PATH="${LEAN_LIB_DIR}"\` (e.g. \`lean -R "${roundDir}" "${path.join(roundDir, 'Partial.lean')}"\`) and fix ANY Lean compiler errors until exit code = 0!`,
      `4. Write the final JSON payload to \`${resultFilePath}\` (the workbench backend will automatically run Pass 1 \`Diagnose.lean\` + Pass 2 \`Certificates.lean\` + \`#print axioms\` audit on your \`partialLean\`!).`,
      ``,
      `## Required JSON Schema for \`${resultFilePath}\``,
      `\`\`\`json`,
      `{`,
      `  "newRound": {`,
      `    "roundNumber": ${roundNumber},`,
      `    "summary": "简明中文概述本轮建模与诊断发现",`,
      `    "clauseMap": [`,
      `      { "id": "R1", "section": "Interface", "excerpt": "Spec原文逐字片段", "kind": "deterministic|choice|hole|property", "leanSymbol": "admits/c_*/h_*", "note": "中文说明" }`,
      `    ],`,
      `    "extraction": {`,
      `      "choices": [{ "name": "choiceName", "candidates": ["tagA", "tagB"] }],`,
      `      "holes": [{ "name": "holeName" }]`,
      `    },`,
      `    "partialLean": "import LeanSpecCore\\nopen LeanSpec\\n...",`,
      `    "issues": [`,
      `      {`,
      `        "id": "ISS-1",`,
      `        "type": "ambiguity|incompleteness|contradiction|bug",`,
      `        "severity": "high|medium|low",`,
      `        "choiceName": "choiceName or null",`,
      `        "holeName": "holeName or null",`,
      `        "title": "问题简明中文标题",`,
      `        "description": "中文说明",`,
      `        "specExcerpt": "Spec原文逐字片段（用于标红）",`,
      `        "evidenceSummary": "基于 Lean admits 与反例 witness 的证据",`,
      `        "trace": {`,
      `          "cycles": ["C0", "C1", "C2"],`,
      `          "stimulus": [{ "signal": "sig", "values": ["1", "0", "0"] }],`,
      `          "models": [`,
      `            { "modelName": "Kchoice.tagA", "signals": [{ "signal": "out", "values": ["0", "0", "1"] }] },`,
      `            { "modelName": "Kchoice.tagB", "signals": [{ "signal": "out", "values": ["0", "1", "0"] }] }`,
      `          ]`,
      `        }`,
      `      }`,
      `    ],`,
      `    "questions": [`,
      `      { "id": "Q1", "issueIds": ["ISS-1"], "question": "中文澄清问题", "suggestedOptions": ["选项A", "选项B", "留作实现自由度（Don't Care）"] }`,
      `    ]`,
      `  },`,
      `  "status": "waiting_answers"`,
      `}`,
      `\`\`\``,
      `IMPORTANT: Write valid UTF-8 JSON to \`${resultFilePath}\`, and also print a concise summary when done.`,
    ].join('\n');
  }

  if (action === 'revise_and_diagnose') {
    const qaLines = (latestRound?.questions || []).map(
      (q) => `- [${q.id}] ${q.question}\n  Designer Answer: ${q.answer || '(unanswered)'}`
    );
    return [
      ...commonHeader,
      ``,
      `## Latest Round (${latestRound?.roundNumber}) Q&A`,
      ...qaLines,
      extra.note ? `\n## Note\n${extra.note}` : '',
      ``,
      `## Task: Revise Spec from Designer Answers + Pin Check`,
      `1. Revise the natural-language Spec into N_${latestRound?.roundNumber} faithfully incorporating every answer.`,
      `2. Construct \`pinnedCfgExpr\` (a valid Lean \`Cfg\` expression for Round ${latestRound?.roundNumber}'s \`Partial.lean\`, e.g. \`{ defaultCfg with ... }\`) so the workbench runs \`PinCheck.lean\` (\`emitDecided\` / \`emitDeadness\`).`,
      `3. Author a clean, self-contained cycle-level \`UnifiedLeanSpec.lean\` and verify it compiles with \`${leanBin}\` (exit 0).`,
      `4. Write the result JSON to \`${resultFilePath}\`:`,
      `\`\`\`json`,
      `{`,
      `  "revisedSpec": "# Revised Spec Markdown...",`,
      `  "specDiffSummary": "简明列出3-5条关键修改",`,
      `  "pinnedCfgExpr": "{ defaultCfg with ... }",`,
      `  "finalLeanSpec": { "leanCode": "-- compiled UnifiedLeanSpec.lean" },`,
      `  "status": "ready_to_prove",`,
      `  "statusMessage": "已完成 Spec 修订与回归验证"`,
      `}`,
      `\`\`\``,
    ].join('\n');
  }

  // consistency_proof
  return [
    ...commonHeader,
    ``,
    `## Task: Stage 1 Final Consistency Proof & Transaction-Level Refinement (S_C ⊑ S_T)`,
    `1. Formalize the finalized cycle-level model S_C, prove 3-5 functional theorems + transaction-level abstraction S_T + refinement theorem S_C ⊑ S_T in pure Lean 4 (NO Mathlib, ZERO \`sorry\`).`,
    `2. Append \`#print axioms <exact_theorem_name>\` immediately after EVERY theorem listed in \`properties\`.`,
    `3. Verify compilation with \`${leanBin}\` until exit code = 0 and ZERO \`sorryAx\`.`,
    `4. Write the result JSON to \`${resultFilePath}\`:`,
    `\`\`\`json`,
    `{`,
    `  "consistencyCheck": {`,
    `    "summary": "中文证明总结",`,
    `    "transactionSummary": "S_T 与 S_C ⊑ S_T 说明",`,
    `    "leanCode": "-- full ConsistencyProof.lean with #print axioms",`,
    `    "properties": [`,
    `      { "name": "exact_thm_name", "description": "中文说明", "kind": "functional|refinement" }`,
    `    ]`,
    `  },`,
    `  "finalLeanSpec": { "leanCode": "-- same or S_C LeanSpec" },`,
    `  "status": "finalized",`,
    `  "statusMessage": "所有定理与 S_C ⊑ S_T 通过 Lean 4 内核及 #print axioms 审计"`,
    `}`,
    `\`\`\``,
  ].join('\n');
}

/**
 * Parse one line of stdout from Claude / Codex / OpenCode / generic CLI into a clean human-readable snippet.
 */
function parseAgentStreamLine(agentId, rawLine) {
  const line = rawLine.trim();
  if (!line) return null;

  if (line.startsWith('{') && line.endsWith('}')) {
    try {
      const obj = JSON.parse(line);
      // Antigravity CLI (agy --output-format stream-json) format
      if (obj.event === 'init') {
        return {
          text: `[Antigravity CLI] 会话已建立 (${obj.conversation_id?.slice(0, 8) || 'init'})`,
          isEvent: true,
          conversationId: obj.conversation_id || null,
        };
      }
      if (obj.event === 'step_update' && obj.step_update) {
        const su = obj.step_update;
        if (su.text_delta) {
          return { text: su.text_delta, inline: true };
        }
        if (su.thinking_delta) {
          return { text: su.thinking_delta, inline: true };
        }
        if (su.step_type && su.step_type !== 'user_input' && su.step_type !== 'agent_response') {
          const toolName =
            su.tool_name ||
            su.tool_call?.name ||
            su.tool?.name ||
            su.title ||
            su.step_type;
          const target =
            su.file_path ||
            su.tool_call?.args?.Path ||
            su.tool_call?.args?.TargetFile ||
            su.tool_call?.args?.CommandLine ||
            '';
          const targetShort = target ? ` · ${String(target).slice(0, 72)}` : '';
          return {
            text: `[步骤 #${su.step_index ?? ''}] ${toolName}${targetShort} (${su.state || ''})`,
            isEvent: su.state === 'DONE' || su.state === 'ACTIVE',
          };
        }
        return null;
      }
      if (obj.event === 'result' && obj.result) {
        const respText = obj.result.response || '';
        return respText
          ? { text: respText, finalText: respText }
          : { text: `[Antigravity CLI] 完成 (${obj.result.status || 'DONE'})`, isEvent: true };
      }
      // Claude stream-json format
      if (obj.type === 'system' && obj.session_id) {
        return {
          text: `[Claude Code] 会话已建立 (${String(obj.session_id).slice(0, 8)})`,
          isEvent: true,
          conversationId: obj.session_id,
        };
      }
      if (obj.type === 'assistant' && Array.isArray(obj.message?.content)) {
        const parts = obj.message.content
          .map((c) => {
            if (c.type === 'text') return c.text;
            if (c.type === 'tool_use') return `[工具调用] ${c.name}(${JSON.stringify(c.input || {}).slice(0, 120)})`;
            return '';
          })
          .filter(Boolean);
        return parts.length
          ? {
              text: parts.join('\n'),
              isEvent: parts.some((p) => p.startsWith('[工具调用]')),
              conversationId: obj.session_id || null,
            }
          : null;
      }
      if (obj.type === 'content_block_delta' && obj.delta?.text) {
        return { text: obj.delta.text, inline: true };
      }
      if (obj.type === 'result' && typeof obj.result === 'string') {
        return { text: obj.result, finalText: obj.result, conversationId: obj.session_id || null };
      }
      // Codex --json format
      if (obj.type === 'thread.started' && obj.thread_id) {
        return {
          text: `[Codex] 会话已建立 (${String(obj.thread_id).slice(0, 8)})`,
          isEvent: true,
          conversationId: obj.thread_id,
        };
      }
      if (obj.type === 'item.completed' || obj.type === 'item.started') {
        const it = obj.item || {};
        if (it.type === 'command_execution') {
          return { text: `[命令] ${it.command || ''}`, isEvent: true };
        }
        if (it.type === 'agent_message' && it.text) {
          return { text: it.text, finalText: it.text };
        }
        if (it.type === 'reasoning' && it.text) {
          return { text: `[思考] ${it.text}` };
        }
      }
      // OpenCode --format json format
      if (obj.type === 'text' && (obj.part?.text || obj.text)) {
        const t = obj.part?.text || obj.text;
        return { text: t, finalText: t };
      }
      if (obj.type === 'tool_use' && obj.part?.tool) {
        return { text: `[工具] ${obj.part.tool}`, isEvent: true };
      }
    } catch {
      // fall through as plain text
    }
  }

  return { text: rawLine };
}

function buildSpawnSpec(agent, agentConfig, { prompt, promptFile, cwd, resumeConversationId = null, resumeMessage = null }) {
  const model = (agentConfig.model || '').trim();
  const extraArgs = (agentConfig.extraArgs || '')
    .trim()
    .split(/\s+/)
    .filter(Boolean);

  if (agent.id === 'custom') {
    const template = (agentConfig.customCommand || '').trim();
    const expanded = template
      .replaceAll('{promptFile}', promptFile)
      .replaceAll('{cwd}', cwd);
    return {
      command: expanded,
      args: [],
      useShell: true,
      stdinText: template.includes('{promptFile}') ? null : prompt,
    };
  }

  const bin = agentConfig.binaryPath?.trim() || agent.binary;

  if (agent.id === 'claude') {
    const args = [
      '-p',
      '--output-format',
      'stream-json',
      '--verbose',
      '--permission-mode',
      'bypassPermissions',
    ];
    if (resumeConversationId) args.push('--resume', resumeConversationId);
    if (model) args.push('--model', model);
    args.push(...extraArgs);
    return {
      command: isWin ? 'cmd.exe' : bin,
      args: isWin ? ['/d', '/s', '/c', bin, ...args] : args,
      stdinText: resumeConversationId && resumeMessage ? resumeMessage : prompt,
    };
  }

  if (agent.id === 'codex') {
    const args = resumeConversationId
      ? ['exec', 'resume', resumeConversationId, '--json', '--skip-git-repo-check']
      : [
          'exec',
          '--json',
          '--skip-git-repo-check',
          '-c',
          'approval_policy="never"',
          '-s',
          'workspace-write',
          '--add-dir',
          LEAN_LIB_DIR,
          '--add-dir',
          UPLOADS_ROOT,
          '-C',
          cwd,
        ];
    if (model) args.push('-m', model);
    args.push(...extraArgs, '-');
    return {
      command: isWin ? 'cmd.exe' : bin,
      args: isWin ? ['/d', '/s', '/c', bin, ...args] : args,
      stdinText: resumeConversationId && resumeMessage ? resumeMessage : prompt,
    };
  }

  if (agent.id === 'opencode') {
    const shortMsg = `Read and execute ALL instructions in "${promptFile}" inside directory "${cwd}".`;
    const args = ['run', '--format', 'json', '--auto'];
    if (model) args.push('--model', model);
    args.push(...extraArgs, shortMsg);
    return {
      command: isWin ? 'cmd.exe' : bin,
      args: isWin ? ['/d', '/s', '/c', bin, ...args] : args,
      stdinText: null,
    };
  }

  if (agent.id === 'agy') {
    const agyBin = agentConfig.binaryPath?.trim() || findAgyBinary();
    const shortMsg =
      resumeConversationId && resumeMessage
        ? resumeMessage
        : `Read and execute ALL instructions in "${promptFile}" inside directory "${cwd}".`;
    const args = [
      '--output-format',
      'stream-json',
      '--dangerously-skip-permissions',
      '--add-dir',
      LEAN_LIB_DIR,
      '--add-dir',
      UPLOADS_ROOT,
    ];
    if (resumeConversationId) args.push('--resume', resumeConversationId);
    if (model) args.push('--model', model);
    args.push(...extraArgs, '-p', shortMsg);
    return {
      command: agyBin,
      args,
      stdinText: null,
    };
  }

  // fallback CLI accepting prompt on stdin
  const args = [...extraArgs];
  return {
    command: isWin ? 'cmd.exe' : bin,
    args: isWin ? ['/d', '/s', '/c', bin, ...args] : args,
    stdinText: prompt,
  };
}

function extractLeanSymbols(code = '') {
  const symbols = [];
  for (const m of code.matchAll(/^\s*(?:inductive|structure)\s+([A-Za-z0-9_]+)/gm)) {
    symbols.push(m[1]);
  }
  for (const m of code.matchAll(/^\s*(?:def|theorem)\s+(admits|properties|case|stepC|responseT|prop_[A-Za-z0-9_]+|refinement_[A-Za-z0-9_]+|cfgPin_[A-Za-z0-9_]+)/gm)) {
    symbols.push(m[1]);
  }
  return Array.from(new Set(symbols)).slice(0, 12);
}

const WATCHED_LEAN_PRIORITY = [
  'ConsistencyProof.lean',
  'UnifiedLeanSpec.lean',
  'Certificates.lean',
  'Diagnose.lean',
  'Partial.lean',
];

function startLiveLeanFilePoller(dirsToWatch, onLeanChange) {
  const seenSig = new Map();
  let lastEmittedFile = null;

  const scan = () => {
    const candidates = [];
    for (const dir of dirsToWatch) {
      if (!dir || !existsSync(dir)) continue;
      try {
        for (const name of readdirSync(dir)) {
          if (!name.endsWith('.lean')) continue;
          const fp = path.join(dir, name);
          const st = statSync(fp);
          if (!st.isFile() || st.size === 0) continue;
          const sig = `${st.mtimeMs}:${st.size}`;
          candidates.push({ name, fp, mtimeMs: st.mtimeMs, size: st.size, sig });
        }
      } catch {
        // ignore transient read errors
      }
    }
    if (candidates.length === 0) return;

    // Pick the most recently modified .lean file that changed since last scan
    candidates.sort((a, b) => b.mtimeMs - a.mtimeMs);
    const changed = candidates.find((c) => seenSig.get(c.fp) !== c.sig);
    if (!changed) return;

    // Prefer priority file if multiple changed at same tick
    const target =
      candidates.find((c) => seenSig.get(c.fp) !== c.sig && WATCHED_LEAN_PRIORITY.includes(c.name)) ||
      changed;

    seenSig.set(target.fp, target.sig);
    try {
      const code = readFileSync(target.fp, 'utf8');
      if (!code.trim()) return;
      const lines = code.split(/\r?\n/).length;
      const isNewFile = lastEmittedFile !== target.name;
      lastEmittedFile = target.name;
      onLeanChange({
        fileName: target.name,
        code,
        lines,
        symbols: extractLeanSymbols(code),
        isNewFile,
      });
    } catch {
      // file mid-write, retry next tick
    }
  };

  const timer = setInterval(scan, 450);
  scan();
  return () => clearInterval(timer);
}

function updateLive(session, { phase, stepLabel, detail, level = 'info', extra = {}, recordEvent = true }) {
  const prev = session.liveProgress || { events: [], startedAt: new Date().toISOString() };
  const events = Array.isArray(prev.events) ? [...prev.events] : [];
  if (recordEvent) {
    events.push({
      at: new Date().toISOString(),
      phase,
      stepLabel,
      detail,
      level,
    });
  }
  session.liveProgress = {
    ...prev,
    ...extra,
    startedAt: prev.startedAt || new Date().toISOString(),
    phase,
    stepLabel,
    detail,
    updatedAt: new Date().toISOString(),
    events: events.slice(-24),
  };
  session.statusMessage = detail;
  if (recordEvent) appendLog(session, `[${stepLabel}] ${detail}`, level);
  saveSession(session);
}

/**
 * Spawn local Coding Agent CLI (Claude Code / Codex / OpenCode / Custom),
 * stream its live stdout/stderr into session.liveProgress via SSE,
 * and commit its output through our real Lean 4 Two-Pass Mechanical Certification!
 */
export async function runLocalAgentTask(
  session,
  action,
  agentConfig,
  { extra = {}, commitPayload }
) {
  const detected = await detectLocalAgents();
  const agent = resolveActiveAgent(agentConfig, detected);

  if (!agent.available) {
    const errMsg = `本地 Agent「${agent.name}」当前不可用：${agent.error || '未安装'}。请在右上角「设置 → 本地 Coding Agent」选择已就绪的 CLI 或修复路径。`;
    session.status = 'error';
    updateLive(session, {
      phase: 'error',
      stepLabel: 'Agent 不可用',
      detail: errMsg,
      level: 'error',
    });
    return session;
  }

  const roundNumber =
    action === 'formalize_and_diagnose'
      ? (session.rounds?.length || 0) + 1
      : Math.max(1, session.rounds?.length || 1);
  const roundDir = path.join(sessionDir(session.id), `round_${roundNumber}`);
  mkdirSync(roundDir, { recursive: true });

  const promptFile = path.join(roundDir, `agent_prompt_${action}.md`);
  const resultFilePath = path.join(roundDir, `agent_result_${action}.json`);
  if (existsSync(resultFilePath)) {
    try {
      unlinkSync(resultFilePath);
    } catch {
      // ignore
    }
  }

  const prompt = buildAgentTaskPrompt(session, action, {
    roundNumber,
    roundDir,
    resultFilePath,
    extra,
  });
  writeFileSync(promptFile, prompt, 'utf8');

  const checkpointKey = `${action}_r${roundNumber}`;
  const savedCheckpoint = session.agentCheckpoints?.[checkpointKey] || null;
  const canResumeNative =
    Boolean(savedCheckpoint?.conversationId) &&
    savedCheckpoint.provider === agent.id &&
    ['agy', 'claude', 'codex'].includes(agent.id) &&
    !extra.forceFresh;

  const resumeMessage = canResumeNative
    ? `Previous run was interrupted before finishing. Continue directly from where you left off in "${roundDir}" (reusing existing files like Partial.lean if already created), follow any updated requirements in "${promptFile}", and finish writing valid JSON to "${resultFilePath}".`
    : null;

  const phaseMap = {
    formalize_and_diagnose: 'formalizing',
    revise_and_diagnose: 'revising',
    consistency_proof: 'proving',
  };
  const initialPhase = phaseMap[action] || 'formalizing';
  session.status = initialPhase;
  session.liveProgress = {
    events: [],
    startedAt: new Date().toISOString(),
    agentName: agent.name,
    agentId: agent.id,
    resumedConversationId: canResumeNative ? savedCheckpoint.conversationId : null,
    streamedChars: 0,
    streamPreview: `[${canResumeNative ? '断点续传恢复会话' : '启动本地 Agent'}] ${agent.name} (${agent.binary || agent.id})${canResumeNative ? ` --resume ${savedCheckpoint.conversationId.slice(0, 8)}` : ''}\n工作目录: ${roundDir}\n`,
  };
  updateLive(session, {
    phase: initialPhase,
    stepLabel: canResumeNative ? `${agent.name} 断点续传` : `${agent.name} 启动`,
    detail: canResumeNative
      ? `正在恢复上次中断的 ${agent.name} 会话 (${savedCheckpoint.conversationId.slice(0, 8)})，接着上次进度继续执行…`
      : `已将任务透传给本地 ${agent.name}，正在实时接收输出…`,
    extra: { agentName: agent.name, agentId: agent.id },
  });

  const spawnSpec = buildSpawnSpec(agent, agentConfig, {
    prompt,
    promptFile,
    cwd: roundDir,
    resumeConversationId: canResumeNative ? savedCheckpoint.conversationId : null,
    resumeMessage,
  });

  const sep = isWin ? ';' : ':';
  const env = buildCleanCliEnv({
    LEAN_PATH: [roundDir, LEAN_LIB_DIR, process.env.LEAN_PATH].filter(Boolean).join(sep),
  });

  // Watch workspace .lean files in real time so Partial.lean / UnifiedLeanSpec.lean / ConsistencyProof.lean
  // appear live on the right pane the instant the Agent writes or edits them on disk!
  const stopLeanPoller = startLiveLeanFilePoller(
    [roundDir, sessionDir(session.id)],
    ({ fileName, code, lines, symbols, isNewFile }) => {
      updateLive(session, {
        phase: session.status,
        stepLabel: `实时 Lean 源码 · ${fileName}`,
        detail: `${isNewFile ? '已生成' : '正在更新'} ${fileName}（共 ${lines} 行${symbols.length ? ` · 含 ${symbols.slice(0, 4).join(', ')}` : ''}）`,
        level: 'info',
        recordEvent: true,
        extra: {
          liveLeanFile: fileName,
          liveLeanCode: code,
          liveLeanLineCount: lines,
          liveLeanSymbols: symbols,
          liveLeanUpdatedAt: new Date().toISOString(),
        },
      });
    }
  );

  return new Promise((resolve) => {
    const proc = spawn(spawnSpec.command, spawnSpec.args, {
      cwd: roundDir,
      env,
      shell: Boolean(spawnSpec.useShell),
      windowsHide: true,
      stdio: ['pipe', 'pipe', 'pipe'],
    });

    const entry = { proc, cancelled: false };
    activeAgentProcesses.set(session.id, entry);

    if (spawnSpec.stdinText) {
      proc.stdin.write(spawnSpec.stdinText, 'utf8');
    }
    proc.stdin.end();

    let streamLog = session.liveProgress.streamPreview || '';
    let lastFinalText = '';
    let totalChars = 0;
    let lastEmitAt = 0;
    let stdoutBuf = '';
    let stderrBuf = '';

    const flushStream = (force = false, eventText = null) => {
      const now = Date.now();
      if (!force && now - lastEmitAt < 250) return;
      lastEmitAt = now;
      updateLive(session, {
        phase: session.status,
        stepLabel: `${agent.name} 执行中`,
        detail: eventText || `本地 ${agent.name} 正在工作（已输出 ${totalChars} 字符）…`,
        recordEvent: Boolean(eventText),
        extra: {
          streamedChars: totalChars,
          streamPreview: streamLog.slice(-3600),
          agentName: agent.name,
        },
      });
    };

    const handleChunk = (chunk, isErr) => {
      const str = chunk.toString('utf8');
      totalChars += str.length;
      if (isErr) {
        stderrBuf += str;
        const lines = stderrBuf.split(/\r?\n/);
        stderrBuf = lines.pop() || '';
        for (const l of lines) {
          if (l.trim()) streamLog += `[stderr] ${l}\n`;
        }
        flushStream(false);
        return;
      }

      stdoutBuf += str;
      const lines = stdoutBuf.split(/\r?\n/);
      stdoutBuf = lines.pop() || '';
      for (const l of lines) {
        const parsed = parseAgentStreamLine(agent.id, l);
        if (!parsed) continue;
        if (parsed.conversationId) {
          session.agentCheckpoints = session.agentCheckpoints || {};
          session.agentCheckpoints[checkpointKey] = {
            provider: agent.id,
            conversationId: parsed.conversationId,
            roundDir,
            updatedAt: new Date().toISOString(),
          };
          saveSession(session);
        }
        if (parsed.finalText) lastFinalText = parsed.finalText;
        streamLog += parsed.inline ? parsed.text : `${parsed.text}\n`;
        if (parsed.isEvent) {
          flushStream(true, parsed.text.slice(0, 140));
        }
      }
      flushStream(false);
    };

    proc.stdout.on('data', (c) => handleChunk(c, false));
    proc.stderr.on('data', (c) => handleChunk(c, true));

    proc.on('error', (err) => {
      stopLeanPoller();
      activeAgentProcesses.delete(session.id);
      session.status = 'error';
      updateLive(session, {
        phase: 'error',
        stepLabel: '启动失败',
        detail: `无法启动 ${agent.name}：${err.message}`,
        level: 'error',
        extra: { streamPreview: streamLog.slice(-3600) },
      });
      resolve(session);
    });

    proc.on('close', async (code) => {
      stopLeanPoller();
      activeAgentProcesses.delete(session.id);

      if (stdoutBuf.trim()) {
        const p = parseAgentStreamLine(agent.id, stdoutBuf);
        if (p?.text) streamLog += `${p.text}\n`;
        if (p?.finalText) lastFinalText = p.finalText;
      }
      if (stderrBuf.trim()) streamLog += `[stderr] ${stderrBuf}\n`;

      if (entry.cancelled) {
        session.status = session.rounds?.length > 0 ? 'waiting_answers' : 'idle';
        updateLive(session, {
          phase: session.status,
          stepLabel: '已取消',
          detail: `已手动停止本地 ${agent.name} 任务`,
          level: 'warn',
          extra: { streamPreview: streamLog.slice(-3600) },
        });
        return resolve(session);
      }

      // Check if Agent wrote agent_result_*.json OR printed JSON payload to stdout
      let payload = null;
      if (existsSync(resultFilePath)) {
        try {
          payload = JSON.parse(readFileSync(resultFilePath, 'utf8'));
        } catch (e) {
          streamLog += `\n[workbench] 无法解析 ${path.basename(resultFilePath)}: ${e.message}\n`;
        }
      }
      if (!payload && lastFinalText) {
        try {
          payload = extractJson(lastFinalText);
        } catch {
          // ignore
        }
      }
      if (!payload) {
        try {
          payload = extractJson(streamLog);
        } catch {
          // ignore
        }
      }

      if (!payload) {
        // If native --resume failed (e.g. expired conversation ID), clear stale checkpoint and auto-retry using disk checkpoint!
        if (canResumeNative && !extra.forceFresh) {
          if (session.agentCheckpoints) delete session.agentCheckpoints[checkpointKey];
          saveSession(session);
          appendLog(session, `恢复旧会话失败（exit ${code}），自动降级为基于磁盘已有文件的断点续跑…`, 'warn');
          const retryRes = await runLocalAgentTask(session, action, agentConfig, {
            extra: { ...extra, forceFresh: true },
            commitPayload,
          });
          return resolve(retryRes);
        }
        session.status = 'error';
        updateLive(session, {
          phase: 'error',
          stepLabel: `${agent.name} 退出 (${code})`,
          detail: `${agent.name} 已结束（exit ${code}），但未生成有效的 ${path.basename(resultFilePath)} 结果文件。可展开日志查看详细输出。`,
          level: 'error',
          extra: { streamPreview: streamLog.slice(-3600) },
        });
        return resolve(session);
      }

      // Clear completed checkpoint once payload is produced
      if (session.agentCheckpoints?.[checkpointKey]) {
        delete session.agentCheckpoints[checkpointKey];
        saveSession(session);
      }

      try {
        session.status = action === 'formalize_and_diagnose' ? 'diagnosing' : session.status;
        updateLive(session, {
          phase: session.status,
          stepLabel: 'Lean 4 内核核证',
          detail: `已收到 ${agent.name} 产出，正在用本机 Lean 4 执行 Pass 1/2 机械认证与 #print axioms 审计…`,
          extra: { streamPreview: streamLog.slice(-3600) },
        });
        const updated = await commitPayload(session, payload);
        resolve(updated);
      } catch (err) {
        session.status = 'error';
        updateLive(session, {
          phase: 'error',
          stepLabel: '核证失败',
          detail: `提交 ${agent.name} 结果时出错：${err.message}`,
          level: 'error',
          extra: { streamPreview: streamLog.slice(-3600) },
        });
        resolve(session);
      }
    });
  });
}
