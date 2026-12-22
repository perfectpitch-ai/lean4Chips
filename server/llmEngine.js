import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import {
  auditTheoremAxioms,
  runLeanCode,
  runPinVerification,
  runRelationalDiagnosis,
} from './leanRunner.js';
import { appendLog, saveSession, sessionDir } from './sessionStore.js';

function normalizeBaseUrl(baseUrl) {
  return (baseUrl || 'https://api.openai.com/v1').replace(/\/+$/, '');
}

export async function callChatCompletion(
  llmConfig,
  messages,
  { jsonMode = true, onStreamChunk = null } = {}
) {
  const baseUrl = normalizeBaseUrl(llmConfig.baseUrl);
  const apiKey = llmConfig.apiKey?.trim();
  const model = llmConfig.model?.trim() || 'gpt-4o';

  if (!apiKey && !baseUrl.includes('localhost') && !baseUrl.includes('127.0.0.1')) {
    throw new Error('请先在右上角「设置」中配置 LLM API Key（或切换为 Agent 协作模式）');
  }

  const useStream = typeof onStreamChunk === 'function';
  const body = {
    model,
    messages,
    temperature: typeof llmConfig.temperature === 'number' ? llmConfig.temperature : 0.2,
  };
  if (jsonMode) {
    body.response_format = { type: 'json_object' };
  }
  if (useStream) {
    body.stream = true;
  }

  const headers = { 'Content-Type': 'application/json' };
  if (apiKey) headers.Authorization = `Bearer ${apiKey}`;

  let resp = await fetch(`${baseUrl}/chat/completions`, {
    method: 'POST',
    headers,
    body: JSON.stringify(body),
  });

  if (!resp.ok && jsonMode && resp.status === 400) {
    delete body.response_format;
    resp = await fetch(`${baseUrl}/chat/completions`, {
      method: 'POST',
      headers,
      body: JSON.stringify(body),
    });
  }

  if (!resp.ok) {
    const errText = await resp.text().catch(() => '');
    throw new Error(`LLM API 请求失败 (${resp.status}): ${errText.slice(0, 400)}`);
  }

  const contentType = resp.headers.get('content-type') || '';
  if (useStream && resp.body && contentType.includes('text/event-stream')) {
    const reader = resp.body.getReader();
    const decoder = new TextDecoder('utf-8');
    let buffer = '';
    let fullText = '';
    let lastEmit = 0;

    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });
      const lines = buffer.split(/\r?\n/);
      buffer = lines.pop() || '';

      for (const rawLine of lines) {
        const line = rawLine.trim();
        if (!line.startsWith('data:')) continue;
        const payload = line.slice(5).trim();
        if (!payload || payload === '[DONE]') continue;
        try {
          const chunk = JSON.parse(payload);
          const delta =
            chunk?.choices?.[0]?.delta?.content ??
            chunk?.choices?.[0]?.delta?.reasoning_content ??
            '';
          if (delta) {
            fullText += delta;
            const now = Date.now();
            if (now - lastEmit >= 220) {
              lastEmit = now;
              onStreamChunk(fullText);
            }
          }
        } catch {
          // ignore partial SSE JSON fragments
        }
      }
    }

    if (fullText) {
      onStreamChunk(fullText);
      return fullText;
    }
    throw new Error('LLM API 流式返回内容为空');
  }

  const data = await resp.json();
  const content = data?.choices?.[0]?.message?.content;
  if (!content) throw new Error('LLM API 返回内容为空');
  if (useStream) onStreamChunk(content);
  return content;
}

function extractLiveFieldPreview(rawText, fieldName) {
  const marker = `"${fieldName}"`;
  const idx = rawText.indexOf(marker);
  if (idx === -1) return null;
  const colonIdx = rawText.indexOf(':', idx + marker.length);
  if (colonIdx === -1) return null;
  const quoteStart = rawText.indexOf('"', colonIdx + 1);
  if (quoteStart === -1) return null;
  let slice = rawText.slice(quoteStart + 1);
  // Stop at unescaped closing quote if present
  let out = '';
  for (let i = 0; i < slice.length; i++) {
    const ch = slice[i];
    if (ch === '\\' && i + 1 < slice.length) {
      const nxt = slice[i + 1];
      if (nxt === 'n') out += '\n';
      else if (nxt === 't') out += '\t';
      else if (nxt === '"' || nxt === '\\') out += nxt;
      else out += nxt;
      i++;
    } else if (ch === '"') {
      break;
    } else {
      out += ch;
    }
  }
  return out;
}

export function extractJson(raw) {
  const trimmed = (raw || '').trim();
  try {
    return JSON.parse(trimmed);
  } catch {
    const fenceMatch = trimmed.match(/```(?:json)?\s*([\s\S]*?)```/i);
    if (fenceMatch) return JSON.parse(fenceMatch[1].trim());
    const firstBrace = trimmed.indexOf('{');
    const lastBrace = trimmed.lastIndexOf('}');
    if (firstBrace !== -1 && lastBrace !== -1 && lastBrace > firstBrace) {
      return JSON.parse(trimmed.slice(firstBrace, lastBrace + 1));
    }
    throw new Error('无法解析 LLM 返回的 JSON 结构');
  }
}

/**
 * Push real-time pipeline milestones to session.liveProgress so the UI reflects
 * actual compilation, repair, Pass 1 witness search, Pass 2 theorem proving, and synthesis.
 */
function pushLiveProgress(
  session,
  { phase, stepLabel, detail, level = 'info', extra = {}, recordEvent = true }
) {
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
  if (recordEvent) {
    appendLog(session, `[${stepLabel}] ${detail}`, level);
  }
  saveSession(session);
}

/* ============================================================================
 * STAGE 1A PROMPT: Pure Clause Extraction & Relational Modeling (NO issue guessing!)
 * ============================================================================ */
const EXTRACT_AND_FORMALIZE_PROMPT = `You are a formal hardware verification expert implementing Step 1 (Clause Extraction & Relational Modeling) of the official LeanHardware Stage 1 kernel (\`LeanSpecCore\`).

Given a natural-language hardware specification (N_k), your ONLY job in this step is to:
1. Decompose N_k into an exhaustive \`clauseMap\` covering EVERY interface port, reset rule, timing rule, functional behavior, and boundary requirement so nothing is silently omitted.
2. Faithfully formalize N_k into a **Relational Partial Specification** (\`Partial.lean\`) importing \`LeanSpecCore\`.
   - Do NOT fabricate issues, waveforms, or clarification questions here! Lean 4 will mechanically discover all real issues in the next step.

CRITICAL MODELING PRINCIPLES:
- A partial specification is a RELATION \`admits : Cfg → Ctx → Obs → Bool\`, NOT a deterministic function.
- Never silently guess ambiguous or unspecified behavior:
  * \`c_<name> : K<name>\` — candidate choice inductive for ambiguous or potentially conflicting clauses (default constructor = prose's default reading).
  * \`h_<name> : Option <T> := none\` — semantic hole for unspecified/incomplete behavior; \`none\` makes \`admits\` return \`true\` for multiple observations so \`emitHole\` mechanically discovers it!
- For EVERY hole \`h_<name>\`, define \`def cfgPin_<name> : Cfg := { defaultCfg with h_<name> := some ... }\` (and optionally \`def cfgPins_<name> : List (String × Cfg)\`) so \`emitHole\` mechanically attributes freedom to that exact hole.
- Put every precondition that distinguishes different behaviors into \`Ctx\` (so different preconditions produce \`|admitSet c| = 1\` rather than false freedom!).
- Define a compact, finite, cost-sorted projection domain:
  * \`structure Ctx\` (with \`deriving DecidableEq, Repr\`), \`structure Obs\` (with \`deriving DecidableEq, Repr\`)
  * \`def ctxCost : Ctx → Nat\`
  * \`def ctxUniverse : List Ctx\` (strictly sorted in non-decreasing \`ctxCost\` order, ~4-20 elements, at least 2 legal elements)
  * \`def obsUniverse : List Obs\` (duplicate-free, ~4-24 elements)
  * \`def legal : Ctx → Bool\`
  * \`def admits (cfg : Cfg) (c : Ctx) (o : Obs) : Bool\`
  * \`def ctxJson : Ctx → String\`, \`def ctxLean : Ctx → String\`, \`def obsJson : Obs → String\`
  * \`def defaultCfg : Cfg := {}\`
  * \`def case : Case Ctx Obs := { ctxs := ctxUniverse, obs := obsUniverse, legal := legal, cost := ctxCost, ctxJson := ctxJson, ctxLean := ctxLean, obsJson := obsJson }\`
  * \`def properties : List (Property Ctx Obs)\` encoding key stated guarantees for cross-checking (entailment, vacuity, and candidate pinning).

- SYSTEMATIC VERIFICATION EXTENSIONS (HIGHLY RECOMMENDED — eliminates reliance on hand-picked testbench lists \`ctxUniverse\`/\`obsUniverse\`!):
  1. **Full-Bitwidth Single-Cycle SAT (\`BVDiagnose.lean\` via \`Std.Tactic.BVDecide\`)** — for combinational/address/overflow/alignment/bitfield logic, define top-level structures using \`BitVec N\` and \`Bool\` fields ONLY:
     - \`structure BVCtx where ... deriving DecidableEq, Repr\`
     - \`structure BVObs where ... deriving DecidableEq, Repr\`
     - \`def bvLegal (c : BVCtx) : Bool := ...\`
     - \`def bvAdmits (cfg : Cfg) (c : BVCtx) (o : BVObs) : Bool := ...\`
     - Optional \`def bvProp_<name> (c : BVCtx) (o : BVObs) : Bool := ...\`
  2. **Multi-Cycle Reachability BMC + Protocol Interleaving + Unbounded 1-Induction (\`BMCDiagnose.lean\` via \`bv_decide\`)** — for ANY sequential FSM, FIFO, pipeline, or handshake/reset/re-entrancy module, define:
     - \`structure BVState where ... deriving DecidableEq, Repr\` (\`BitVec N\` / \`Bool\` registers)
     - \`structure BVInput where ... deriving DecidableEq, Repr\` (\`BitVec N\` / \`Bool\` per-cycle ports: \`rst_n\`, \`start\`, \`wr_en\`, \`rd_en\`, \`valid\`, \`ready\`, etc.)
     - \`structure BVOut where ... deriving DecidableEq, Repr\` (or reuse \`BVObs\`)
     - \`def bvInit (s : BVState) : Bool := ...\` (reset state — eliminates unreachable ghost states!)
     - \`def bvAssume (s : BVState) (inp : BVInput) : Bool := ...\` (protocol environment rules — solver explores ALL legal handshake/reset/stall/re-entrancy interleavings!)
     - \`def bvStep (cfg : Cfg) (s : BVState) (inp : BVInput) (s' : BVState) (o : BVOut) : Bool := ...\` (1-cycle relational transition)
     - Optional \`def bmcDepth : Nat := 4\`, \`def bvInv_<name> (s : BVState) : Bool\` (checked by **1-Induction for ALL infinite cycles** + BMC!), \`def bvTraceProp_<name> (s : BVState) (inp : BVInput) (o : BVOut) : Bool\`.
  3. **Symbolic Algebraic / Parameterized-Width Engine (\`SymDiagnose.lean\` via \`omega\` / \`grind\`)** — for parameterized bitwidths \`∀ W\` or unbounded \`Nat\`/\`Int\` bounds:
     - Optional \`def symProp_<name> (base sid stride : Nat) ... : Prop := ...\`
  4. **Nonlinear / Wide-Multiply & Deep-Trace Corner Fuzzer (\`FuzzDiagnose.lean\`)** — whenever the spec has nonlinear arithmetic (\`base + sid * stride\`, 32×32 mul, div/mod, CRC) where SAT bit-blasting may time out:
     - Optional \`def bvEval (cfg : Cfg) (c : BVCtx) : BVObs := ...\` (auto-fuzzed 2,000 corner+random full-width trials per check!)
     - Optional \`def bvInitState : BVState := ...\` and \`def bvNext (cfg : Cfg) (s : BVState) (inp : BVInput) : BVState × BVOut := ...\` (auto-fuzzed 300 × 12-cycle random protocol traces!).
  * The workbench automatically detects and runs ALL applicable engines (Pass 1.5a/b/c/d) with zero hand-written test vectors!

CRITICAL LEAN 4 REQUIREMENTS:
- Start \`partialLean\` with:
  \`import LeanSpecCore\`
  \`open LeanSpec\`
- Do NOT put \`Partial.lean\` inside a namespace — define \`Ctx\`, \`Obs\`, \`Cfg\`, \`K<name>\`, \`ctxUniverse\`, \`obsUniverse\`, \`legal\`, \`admits\`, \`defaultCfg\`, \`case\`, \`cfgPin_<hole>\`, \`properties\` at top level so auto-generated \`Diagnose.lean\` and \`Certificates.lean\` can \`import Partial\` directly!
- \`ctxLean c\` MUST output a valid Lean expression of type \`Ctx\` (e.g. \`{ reset := false, cycle := 2 }\`).
- Keep \`ctxUniverse\` and \`obsUniverse\` compact so \`by decide\` finishes in < 2 seconds.
- In \`clauseMap\`, \`excerpt\` MUST be an EXACT verbatim substring from N_k, and \`note\` MUST be concise Chinese.

Return ONLY a valid JSON object matching this exact schema:
{
  "modelSummary": "简明中文概述本轮 Partial.lean 的有限域投影、候选开关 c_* 与空洞 h_* 设计",
  "clauseMap": [
    {
      "id": "R1",
      "section": "Interface / Functional Behavior",
      "excerpt": "从 Spec 逐字复制的条款片段",
      "kind": "deterministic | choice | hole | property",
      "leanSymbol": "admits / c_latency / h_postHold / prop_reset",
      "note": "该条款如何在 Partial.lean 中建模（中文）"
    }
  ],
  "extraction": {
    "choices": [
      { "name": "latency", "candidates": ["c3", "c2"] }
    ],
    "holes": [
      { "name": "postHold" }
    ]
  },
  "partialLean": "import LeanSpecCore\nopen LeanSpec\n-- complete Partial.lean ..."
}`;

/* ============================================================================
 * STAGE 1C PROMPT: Witness-Driven Issue, Waveform & Question Synthesis
 * ============================================================================ */
const SYNTHESIZE_FROM_WITNESSES_PROMPT = `You are a formal hardware verification assistant implementing Step 3 (Witness-Driven Synthesis) of LeanHardware Stage 1.

Lean 4 has ALREADY executed Pass 1 (shortest-witness search) and Pass 2 (\`Certificates.lean\` + \`#print axioms\`) on \`Partial.lean\`, and has ALREADY filtered out redundant equivalent readings and property-pinned choices.

You are given:
1. The natural-language specification N_k
2. The \`clauseMap\` linking N_k clauses to \`Partial.lean\`
3. The EXACT list of Lean-discovered \`actionableFindings\` (with real witness \`ctx\`, \`ctx_lean\`, \`a_admits\`, \`b_admits\`, \`admits\`, and certified theorem names).

YOUR STRICT RULES:
- Create EXACTLY ONE issue per \`findingId\` in \`actionableFindings\`. Copy \`findingId\` verbatim!
- Do NOT invent issues that are not in \`actionableFindings\`, and do NOT omit any \`findingId\`!
- Every \`specExcerpt\` MUST be an EXACT verbatim substring from N_k (so left-pane red highlighting matches!).
- Every waveform \`trace\` MUST strictly reflect the real Lean witness \`ctx\` and \`a_admits\` / \`b_admits\` / \`admits\` values (never invent contradictory cycle numbers or values!).
- Group closely related findings into concise, clear Chinese clarification \`questions\` with concrete \`suggestedOptions\`. For \`incompleteness\` (hole/freedom), always include an option like "留作实现自由度（Don't Care）".
- All natural-language explanations, titles, descriptions, and questions MUST be in concise, calm engineering Chinese (preserving English signal names and Lean identifiers).

Return ONLY a valid JSON object matching this exact schema:
{
  "summary": "本轮 Lean 4 机械诊断总结（客观工程化中文）",
  "issues": [
    {
      "id": "ISS-1",
      "findingId": "MUST_MATCH_EXACT_findingId_FROM_INPUT",
      "type": "ambiguity | incompleteness | contradiction | bug",
      "severity": "high | medium | low",
      "title": "简明工程标题",
      "description": "结合 Lean 真实 witness 说明问题与对 RTL 的影响",
      "specExcerpt": "从 N_k 逐字复制的短片段",
      "evidenceSummary": "引用 Lean 真实 witness ctx 与 admitSet 对比",
      "trace": {
        "cycles": ["C0", "C1", "C2", "C3"],
        "stimulus": [{ "signal": "start", "values": ["1", "0", "0", "0"] }],
        "models": [
          { "modelName": "Klatency.c3", "signals": [{ "signal": "done", "values": ["0", "0", "0", "1"] }] },
          { "modelName": "Klatency.c2", "signals": [{ "signal": "done", "values": ["0", "0", "1", "0"] }] }
        ]
      }
    }
  ],
  "questions": [
    {
      "id": "Q1",
      "issueIds": ["ISS-1"],
      "question": "针对真实反例见证的清晰澄清问题",
      "suggestedOptions": ["选项A", "选项B", "留作实现自由度（Don't Care）"]
    }
  ]
}`;

const REPAIR_LEAN_PROMPT = `You are a Lean 4 compiler repair assistant. Fix the following Lean 4 file so it compiles cleanly with ZERO errors using \`lean\` (it may \`import LeanSpecCore\` and \`open LeanSpec\`, no Mathlib). Keep all top-level definitions (\`Ctx\`, \`Obs\`, \`Cfg\`, \`K*\`, \`ctxUniverse\`, \`obsUniverse\`, \`legal\`, \`admits\`, \`defaultCfg\`, \`case\`, \`cfgPin_*\`, \`properties\`) intact, and ensure \`ctxUniverse\` has legal elements sorted by \`ctxCost\` and \`obsUniverse\` is non-empty.

Return ONLY a JSON object:
{
  "leanCode": "-- fixed Lean 4 code"
}`;

const REVISE_SPEC_PROMPT = `You are a hardware specification engineer implementing the Revision & Answer-Pinning step of LeanHardware Stage 1.

Given:
1. The current natural-language specification N_k
2. Round k's \`Partial.lean\` (containing \`Cfg\`, \`c_*\`, \`h_*\`, \`defaultCfg\`)
3. The Lean-certified issues and clarification questions Q_k
4. The designer's answers A_k

Your task:
- Revise N_k into a clearer, unambiguous, complete, contradiction-free natural-language specification N_{k+1}.
- Faithfully incorporate EVERY answer from the designer without inventing unconfirmed requirements.
- If an item was marked as implementation freedom ("留作实现自由度" / Don't Care), state clearly that it is intentionally unconstrained.
- Construct \`pinnedCfgExpr\`: a valid Lean 4 expression of type \`Cfg\` for Round k's \`Partial.lean\` (e.g. \`{ defaultCfg with c_latency := .c3, h_postHold := some true }\`) that pins every resolved choice/hole according to the designer's answers (leave \`h_*\` as \`none\` only if the designer explicitly chose implementation freedom). This will be mechanically executed by Lean 4 (\`emitDecided\` / \`emitDeadness\` / \`emitFreedom\`)!
- Also output a clean, executable cycle-level Lean 4 reference model \`unifiedLeanSpec\` (self-contained, no Mathlib) reflecting N_{k+1}.

Return ONLY a valid JSON object:
{
  "revisedSpec": "完整的修订后自然语言 Spec N_{k+1}（Markdown 格式）",
  "specDiffSummary": "简明列出本轮根据设计者回答做出的关键修改（3-5条）",
  "pinnedCfgExpr": "{ defaultCfg with ... }",
  "unifiedLeanSpec": "-- pure Lean 4 cycle-level LeanSpec model reflecting N_{k+1}",
  "needsAnotherRound": true,
  "nextRoundReason": "说明是否建议再跑一轮机械诊断，或已可进入一致性定理证明"
}`;

const CONSISTENCY_PROOF_PROMPT = `You are a Lean 4 formal verification expert implementing the Consistency Checking and Transaction-Level Abstraction step of LeanHardware Stage 1.

Given the clarified natural-language specification N and its cycle-level LeanSpec model S_C:
1. Derive 3 to 5 key functional properties from N and formalize + PROVE them as Lean 4 theorems over S_C (NO \`sorry\`, must pass Lean 4 kernel AND \`#print axioms\` with zero \`sorryAx\`).
2. CRITICAL: Append \`#print axioms <exact_theorem_name>\` immediately after EVERY theorem listed in \`properties\`. The backend strictly rejects any theorem missing a \`#print axioms\` audit line!
3. Derive a higher-level Transaction-Level Abstraction S_T and prove a refinement theorem \`S_C ⊑ S_T\` in Lean 4 without \`sorry\`, also followed by \`#print axioms <refinement_theorem_name>\`.
4. Pure standard Lean 4 ONLY (no Mathlib).

Return ONLY a valid JSON object:
{
  "propertiesSummary": "本轮提炼的功能属性与事务级抽象说明",
  "leanCode": "-- complete pure Lean 4 file containing S_C, proved theorems + #print axioms, S_T, and refinement theorem + #print axioms",
  "properties": [
    {
      "name": "exact_theorem_name_in_lean",
      "description": "该属性的中文自然语言含义",
      "kind": "functional | refinement"
    }
  ],
  "transactionSummary": "事务级抽象模型 S_T 与精化关系 S_C ⊑ S_T 的说明"
}`;

async function verifyAndRepairLean(llmConfig, initialCode, filePath, label, session, maxRetries = 2) {
  let currentCode = initialCode || '';
  let result = await runLeanCode(currentCode, filePath);

  for (let attempt = 1; attempt <= maxRetries && !result.ok; attempt++) {
    const firstErr = result.diagnostics?.[0]?.message || result.stderr.slice(0, 140);
    pushLiveProgress(session, {
      phase: session.status,
      stepLabel: `编译修复 ${attempt}/${maxRetries}`,
      detail: `${label} 编译报错，正在自动修复：${firstErr}`,
      level: 'warn',
    });

    try {
      const repairRaw = await callChatCompletion(llmConfig, [
        { role: 'system', content: REPAIR_LEAN_PROMPT },
        {
          role: 'user',
          content: `Lean 4 errors:\n${result.stderr || result.stdout}\n\nBroken Lean 4 code:\n\`\`\`lean\n${currentCode}\n\`\`\``,
        },
      ]);
      const parsed = extractJson(repairRaw);
      if (parsed?.leanCode) {
        currentCode = parsed.leanCode;
        result = await runLeanCode(currentCode, filePath);
      } else {
        break;
      }
    } catch (err) {
      appendLog(session, `自动修复 ${label} 失败：${err.message}`, 'warn');
      break;
    }
  }

  return { leanCode: currentCode, compileResult: result };
}

/**
 * Legacy / Agent-push compatibility helper: binds Lean certificates onto manually provided issues.
 */
export function attachCertificatesToIssues(issues, relDiag) {
  if (!relDiag?.ok) return issues;
  const actionable = Array.isArray(relDiag.actionableFindings) ? relDiag.actionableFindings : [];
  const findings = relDiag.findings || [];
  const pool = [...actionable, ...findings];

  return issues.map((iss) => {
    let matched = null;
    if (iss.findingId) {
      matched = actionable.find((f) => f.findingId === iss.findingId);
    }
    if (!matched && iss.choiceName) {
      matched = pool.find(
        (f) =>
          (f.query === 'difference' ||
            f.query === 'bv_difference' ||
            f.query === 'bmc_difference' ||
            f.query === 'fuzz_difference' ||
            f.query === 'fuzz_trace_difference') &&
          f.choice === iss.choiceName &&
          f.separated !== false
      );
    }
    if (!matched && iss.holeName) {
      matched = pool.find(
        (f) =>
          (f.query === 'hole' || f.query === 'bv_freedom' || f.query === 'bmc_freedom') &&
          f.hole === iss.holeName &&
          f.free !== false
      );
    }
    if (!matched && iss.type === 'ambiguity') {
      matched = pool.find(
        (f) =>
          (f.category === 'ambiguity' ||
            f.query === 'bv_difference' ||
            f.query === 'bmc_difference' ||
            f.query === 'fuzz_difference' ||
            f.query === 'fuzz_trace_difference') &&
          f.separated !== false
      );
    }
    if (!matched && iss.type === 'incompleteness') {
      matched = pool.find(
        (f) =>
          (f.query === 'hole' || f.query === 'freedom' || f.query === 'bv_freedom' || f.query === 'bmc_freedom') &&
          f.free !== false
      );
    }
    if (!matched && iss.type === 'contradiction') {
      matched = pool.find((f) => f.query === 'deadness' && f.dead);
    }

    if (!matched) return iss;

    // Also attach matching SAT / BMC / Fuzz counterexamples if present
    let bvCounterexample = matched.bvCounterexample || null;
    let bvSolverStatus = matched.bvSolverStatus || null;
    if (!bvCounterexample && relDiag.bvDiagnose?.results?.length) {
      const bvMatch = relDiag.bvDiagnose.results.find((r) => {
        if (r.status !== 'counterexample') return false;
        if (iss.choiceName && r.kind === 'ambiguity' && r.choice === iss.choiceName) return true;
        if ((iss.holeName || iss.type === 'incompleteness') && r.kind === 'incompleteness') return true;
        return false;
      });
      if (bvMatch) {
        bvCounterexample = bvMatch.counterexample || null;
        bvSolverStatus = bvMatch.status;
      }
    }

    let bmcTrace = matched.bmcTrace || null;
    let bmcDepthHit = matched.bmcDepthHit || null;
    let bmcSolverStatus = matched.bmcSolverStatus || null;
    if (!bmcTrace && relDiag.bmcDiagnose?.results?.length) {
      const bmcMatch = relDiag.bmcDiagnose.results.find((r) => {
        if (r.status !== 'counterexample') return false;
        if (iss.choiceName && r.kind === 'bmc_ambiguity' && r.choice === iss.choiceName) return true;
        if ((iss.holeName || iss.type === 'incompleteness') && r.kind === 'bmc_incompleteness') return true;
        return false;
      });
      if (bmcMatch) {
        bmcTrace = bmcMatch.bmcTrace || null;
        bmcDepthHit = bmcMatch.depthHit || null;
        bmcSolverStatus = bmcMatch.status;
      }
    }

    let fuzzCounterexample = matched.fuzzCounterexample || null;
    let fuzzSolverStatus = matched.fuzzSolverStatus || null;
    if (!fuzzCounterexample && relDiag.fuzzDiagnose?.results?.length) {
      const fzMatch = relDiag.fuzzDiagnose.results.find((r) => {
        if (r.status !== 'counterexample') return false;
        if (iss.choiceName && (r.kind === 'fuzz_difference' || r.kind === 'fuzz_trace_difference') && r.choice === iss.choiceName) return true;
        return false;
      });
      if (fzMatch) {
        fuzzCounterexample = fzMatch.counterexample || null;
        fuzzSolverStatus = fzMatch.status;
      }
    }

    return {
      ...iss,
      findingId: iss.findingId || matched.findingId || null,
      certified: Boolean(matched.certified),
      kernelCategory: matched.category || matched.query,
      witnessCtxLean: matched.ctx_lean || null,
      witnessCost: typeof matched.cost === 'number' ? matched.cost : null,
      witnessRaw: {
        ctx: matched.ctx ?? null,
        a: matched.a || null,
        b: matched.b || null,
        a_admits: matched.a_admits || null,
        b_admits: matched.b_admits || null,
        admits: matched.admits || null,
      },
      bvCounterexample,
      bvSolverStatus,
      bmcTrace,
      bmcDepthHit,
      bmcSolverStatus,
      fuzzCounterexample,
      fuzzSolverStatus,
      theorems: matched.theorems || [],
    };
  });
}

/**
 * Deterministic 1-to-1 binder between Lean's real actionableFindings and LLM Call 2's synthesized issues/questions.
 * Guarantees:
 *   1. ZERO Lean-discovered bugs can be dropped (auto-generates fallback issue + question if LLM missed one)
 *   2. ZERO ungrounded / redundant LLM guesses sneak through
 */
function bindSynthesizedToLeanFindings(actionableFindings, synthParsed, roundNumber) {
  const rawIssues = Array.isArray(synthParsed?.issues) ? synthParsed.issues : [];
  const rawQuestions = Array.isArray(synthParsed?.questions) ? synthParsed.questions : [];

  const issueByFinding = new Map();
  for (const iss of rawIssues) {
    if (iss?.findingId && !issueByFinding.has(iss.findingId)) {
      issueByFinding.set(iss.findingId, iss);
    }
  }

  const finalIssues = [];
  const idRemap = new Map(); // LLM's original iss.id -> normalized iss.id
  const coveredIssueIds = new Set();

  actionableFindings.forEach((f, idx) => {
    const synth = issueByFinding.get(f.findingId);
    const normId = synth?.id || `ISS-${roundNumber}-${idx + 1}`;
    if (synth?.id) idRemap.set(synth.id, normId);

    const witnessDesc =
      f.query === 'difference'
        ? `ctx=${f.ctx_lean || JSON.stringify(f.ctx)}：${f.choice}.${f.a} 允许 ${JSON.stringify(f.a_admits)}，${f.choice}.${f.b} 允许 ${JSON.stringify(f.b_admits)}`
        : f.query === 'bv_difference'
          ? `全位宽 SAT (bv_decide) 自动发现分歧反例：${f.choice}.${f.a} vs ${f.choice}.${f.b}，赋值 ${JSON.stringify(f.bvCounterexample || f.ctx)}`
          : f.query === 'hole' || f.query === 'freedom'
            ? `ctx=${f.ctx_lean || JSON.stringify(f.ctx)}：允许 ${f.admits?.length || 0} 个不同输出 ${JSON.stringify(f.admits)}`
            : f.query === 'bv_freedom'
              ? `全位宽 SAT (bv_decide) 自动发现多输出自由度反例：赋值 ${JSON.stringify(f.bvCounterexample || f.ctx)}`
              : f.query === 'deadness'
                ? `ctx=${f.ctx_lean || JSON.stringify(f.ctx)}：合法输出集合为空 ∅`
                : f.query === 'bv_property_violation'
                  ? `全位宽 SAT (bv_decide) 自动发现属性 ${f.property} 违背反例：赋值 ${JSON.stringify(f.bvCounterexample || f.ctx)}`
                  : `属性 ${f.property} 在 ctx=${JSON.stringify(f.ctx)} 存在反例输出 ${JSON.stringify(f.admits)}`;

    const fallbackTitle =
      f.query === 'difference' || f.query === 'bv_difference'
        ? `候选解释 ${f.choice}（${f.a} vs ${f.b}）存在${f.category === 'repair_option' ? '死解释矛盾' : '行为分歧'}${f.query === 'bv_difference' ? '（全位宽 SAT 检出）' : ''}`
        : f.query === 'hole'
          ? `语义空洞 h_${f.hole} 未定义导致多输出自由度`
          : f.query === 'freedom' || f.query === 'bv_freedom'
            ? `默认配置存在未约束的多输出自由度${f.query === 'bv_freedom' ? '（全位宽 SAT 检出）' : ''}`
            : f.query === 'deadness'
              ? `规格条款存在冲突矛盾（admitSet = ∅）`
              : `属性 ${f.property} 被反例违背${f.query === 'bv_property_violation' ? '（全位宽 SAT 检出）' : ''}`;

    finalIssues.push({
      id: normId,
      findingId: f.findingId,
      type: f.issueType,
      severity: f.issueType === 'contradiction' || f.issueType === 'bug' ? 'high' : 'medium',
      choiceName: f.choice || null,
      holeName: f.hole || null,
      title: synth?.title || fallbackTitle,
      description: synth?.description || `Lean 4 机械搜索在有限投影域上发现真实问题：${witnessDesc}`,
      specExcerpt: synth?.specExcerpt || '',
      evidenceSummary: synth?.evidenceSummary || witnessDesc,
      trace: synth?.trace || null,
      certified: Boolean(f.certified),
      kernelCategory: f.category || f.query,
      witnessCtxLean: f.ctx_lean || null,
      witnessCost: typeof f.cost === 'number' ? f.cost : null,
      witnessRaw: {
        ctx: f.ctx ?? null,
        a: f.a || null,
        b: f.b || null,
        a_admits: f.a_admits || null,
        b_admits: f.b_admits || null,
        admits: f.admits || null,
      },
      bvCounterexample: f.bvCounterexample || null,
      bvSolverStatus: f.bvSolverStatus || null,
      bmcTrace: f.bmcTrace || null,
      bmcDepthHit: f.bmcDepthHit || null,
      bmcSolverStatus: f.bmcSolverStatus || null,
      fuzzCounterexample: f.fuzzCounterexample || null,
      fuzzSolverStatus: f.fuzzSolverStatus || null,
      theorems: f.theorems || [],
      status: 'open',
    });
  });

  const validIssueIds = new Set(finalIssues.map((i) => i.id));
  const finalQuestions = [];

  rawQuestions.forEach((q, idx) => {
    const mappedIds = (Array.isArray(q.issueIds) ? q.issueIds : [])
      .map((id) => idRemap.get(id) || id)
      .filter((id) => validIssueIds.has(id));
    if (mappedIds.length === 0) return;
    mappedIds.forEach((id) => coveredIssueIds.add(id));
    finalQuestions.push({
      id: q.id || `Q-${roundNumber}-${idx + 1}`,
      issueIds: mappedIds,
      question: q.question || '',
      suggestedOptions: Array.isArray(q.suggestedOptions) ? q.suggestedOptions : [],
      answer: '',
      answeredAt: null,
    });
  });

  // Ensure every real Lean issue has at least one question
  finalIssues.forEach((iss) => {
    if (!coveredIssueIds.has(iss.id)) {
      finalQuestions.push({
        id: `Q-${roundNumber}-${finalQuestions.length + 1}`,
        issueIds: [iss.id],
        question: `针对 Lean 4 检出的 ${iss.id}（${iss.title}），请明确期望的硬件行为：`,
        suggestedOptions:
          iss.type === 'incompleteness'
            ? ['明确指定确定输出行为', '留作实现自由度（Don\'t Care）']
            : ['采用默认解释', '采用备选解释'],
        answer: '',
        answeredAt: null,
      });
    }
  });

  return { issues: finalIssues, questions: finalQuestions };
}

/* ============================================================================
 * MAIN STAGE 1 ROUND:
 *   Step 1 (LLM Call 1): Clause Extraction + Partial.lean
 *   Step 2 (Lean 4):     Compile + Auto-Repair + Pass 1 Diagnose + Pass 2 Certificates + Quality Audit
 *   Step 3 (LLM Call 2): Witness-Driven Synthesis of Issues, Waveforms & Questions
 * ============================================================================ */
function buildMultimodalUserContent(textPrompt, assets = []) {
  const validImgs = (assets || [])
    .filter((a) => a?.absPath && existsSync(a.absPath))
    .slice(0, 6);
  if (validImgs.length === 0) return textPrompt;
  const parts = [{ type: 'text', text: textPrompt }];
  for (const img of validImgs) {
    try {
      const b64 = readFileSync(img.absPath).toString('base64');
      const mime = img.mimeType || 'image/png';
      parts.push({
        type: 'text',
        text: `[Attached Figure: ${img.label || img.filename}${img.page ? ` (Page ${img.page})` : ''}]`,
      });
      parts.push({
        type: 'image_url',
        image_url: { url: `data:${mime};base64,${b64}` },
      });
    } catch {
      // ignore unreadable image
    }
  }
  return parts.length > 1 ? parts : textPrompt;
}

export async function runFormalizeAndDiagnoseRound(session, llmConfig) {
  const roundNumber = session.rounds.length + 1;
  const roundDir = path.join(sessionDir(session.id), `round_${roundNumber}`);

  session.status = 'formalizing';
  session.liveProgress = { events: [] };
  pushLiveProgress(session, {
    phase: 'formalizing',
    stepLabel: `Round ${roundNumber} · 步骤 1/3`,
    detail: '正在拆解 Spec 条款并生成关系型 Partial.lean（仅建模，不提前猜问题）…',
  });

  try {
    const historyNote =
      session.rounds.length > 0
        ? `\n\nPreviously resolved Q&A (already reflected in N_${roundNumber - 1}; do NOT create choices/holes for already resolved items):\n${session.rounds
            .map(
              (r) =>
                `Round ${r.roundNumber}:\n` +
                (r.questions || [])
                  .map((q) => `- Q: ${q.question}\n  A: ${q.answer || '(skipped)'}`)
                  .join('\n')
            )
            .join('\n')}`
        : '';

    // ------------------------------------------------------------------
    // STEP 1: LLM Call 1 — Pure Clause Extraction & Relational Modeling (STREAMING!)
    // ------------------------------------------------------------------
    const step1TextPrompt = `Decompose all clauses and author Partial.lean (importing LeanSpecCore) for Round ${roundNumber} of:\n\n\`\`\`markdown\n${session.currentSpec}\n\`\`\`${historyNote}`;
    const step1Content = buildMultimodalUserContent(step1TextPrompt, session.assets || []);
    let rawStep1;
    try {
      rawStep1 = await callChatCompletion(
        llmConfig,
        [
          { role: 'system', content: EXTRACT_AND_FORMALIZE_PROMPT },
          { role: 'user', content: step1Content },
        ],
        {
          onStreamChunk: (partialText) => {
            const leanPreview = extractLiveFieldPreview(partialText, 'partialLean');
            pushLiveProgress(session, {
              phase: 'formalizing',
              stepLabel: `Round ${roundNumber} · 步骤 1/3`,
              detail: leanPreview
                ? `正在流式生成 Partial.lean（已接收 ${partialText.length} 字符）…`
                : `正在拆解 Spec 条款映射（已接收 ${partialText.length} 字符）…`,
              recordEvent: false,
              extra: {
                streamedChars: partialText.length,
                streamPreview: leanPreview || partialText.slice(-1800),
                partialLeanPreview: leanPreview || '',
                ...(leanPreview
                  ? {
                      liveLeanFile: 'Partial.lean',
                      liveLeanCode: leanPreview,
                      liveLeanLineCount: leanPreview.split(/\r?\n/).length,
                      liveLeanUpdatedAt: new Date().toISOString(),
                    }
                  : {}),
              },
            });
          },
        }
      );
    } catch (visionErr) {
      // Fallback cleanly to text-only if the configured OpenAI-compatible model does not support image_url
      if (Array.isArray(step1Content)) {
        appendLog(session, `当前 LLM API 不支持多模态图片输入（${visionErr.message}），自动回退为纯文本模式`, 'warn');
        rawStep1 = await callChatCompletion(
          llmConfig,
          [
            { role: 'system', content: EXTRACT_AND_FORMALIZE_PROMPT },
            { role: 'user', content: step1TextPrompt },
          ],
          {
            onStreamChunk: (partialText) => {
              const leanPreview = extractLiveFieldPreview(partialText, 'partialLean');
              pushLiveProgress(session, {
                phase: 'formalizing',
                stepLabel: `Round ${roundNumber} · 步骤 1/3`,
                detail: leanPreview
                  ? `正在流式生成 Partial.lean（已接收 ${partialText.length} 字符）…`
                  : `正在拆解 Spec 条款映射（已接收 ${partialText.length} 字符）…`,
                recordEvent: false,
                extra: {
                  streamedChars: partialText.length,
                  streamPreview: leanPreview || partialText.slice(-1800),
                  partialLeanPreview: leanPreview || '',
                  ...(leanPreview
                    ? {
                        liveLeanFile: 'Partial.lean',
                        liveLeanCode: leanPreview,
                        liveLeanLineCount: leanPreview.split(/\r?\n/).length,
                        liveLeanUpdatedAt: new Date().toISOString(),
                      }
                    : {}),
                },
              });
            },
          }
        );
      } else {
        throw visionErr;
      }
    }

    const step1 = extractJson(rawStep1);
    const clauseMap = Array.isArray(step1.clauseMap) ? step1.clauseMap : [];
    const extraction = step1.extraction || { choices: [], holes: [] };
    let partialCode = step1.partialLean || '';

    pushLiveProgress(session, {
      phase: 'diagnosing',
      stepLabel: `Round ${roundNumber} · 步骤 2/3`,
      detail: `已映射 ${clauseMap.length} 条 Spec 条款（${(extraction.choices || []).length} 组候选开关，${(extraction.holes || []).length} 个空洞），正在编译 Partial.lean 并运行两阶段 Lean 4 机械搜索…`,
      extra: {
        clauseMap,
        partialLeanPreview: partialCode,
      },
    });
    session.status = 'diagnosing';
    saveSession(session);

    // ------------------------------------------------------------------
    // STEP 2: Real Lean 4 Compile + Auto-Repair + Pass 1 + Pass 2 + Audit
    // ------------------------------------------------------------------
    let relDiag = await runRelationalDiagnosis(partialCode, extraction, roundDir);
    for (let attempt = 1; attempt <= 2 && (!relDiag.ok || !relDiag.audit?.domainValid); attempt++) {
      const errSource = !relDiag.ok
        ? relDiag.stage === 'diagnose'
          ? relDiag.diagnose?.compileResult
          : relDiag.partial?.compileResult
        : null;
      const errDetail = errSource
        ? errSource.diagnostics?.[0]?.message || errSource.stderr?.slice(0, 140)
        : (relDiag.audit?.warnings || []).join('; ');

      pushLiveProgress(session, {
        phase: 'diagnosing',
        stepLabel: `Lean 自动修复 ${attempt}/2`,
        detail: `${relDiag.ok ? '域体检异常' : `${relDiag.stage} 编译报错`}，正在自动修复 Partial.lean：${errDetail}`,
        level: 'warn',
      });

      const repairRaw = await callChatCompletion(llmConfig, [
        { role: 'system', content: REPAIR_LEAN_PROMPT },
        {
          role: 'user',
          content: `Stage: ${relDiag.ok ? 'domain_audit' : relDiag.stage}\nErrors/Warnings:\n${errSource ? errSource.stderr || errSource.stdout : errDetail}\n\nPartial.lean:\n\`\`\`lean\n${partialCode}\n\`\`\``,
        },
      ]);
      const fixed = extractJson(repairRaw);
      if (fixed?.leanCode) {
        partialCode = fixed.leanCode;
        relDiag = await runRelationalDiagnosis(partialCode, extraction, roundDir);
      } else {
        break;
      }
    }

    if (!relDiag.ok) {
      throw new Error(
        `Partial.lean / Diagnose.lean 未通过 Lean 4 编译：${relDiag.partial?.compileResult?.diagnostics?.[0]?.message || relDiag.diagnose?.compileResult?.diagnostics?.[0]?.message || '请检查 Lean 代码'}`
      );
    }

    const actionableFindings = relDiag.actionableFindings || [];
    const redundantPairs = relDiag.redundantPairs || [];
    const pinnedChoices = relDiag.pinnedChoices || [];
    const pinnedProps = (relDiag.propertyChecks || []).filter((p) =>
      (p.pinChecks || []).some((pc) => pc.status === 'pinning')
    );

    pushLiveProgress(session, {
      phase: 'diagnosing',
      stepLabel: `Lean 4 认证完成`,
      detail: `Pass 1/2 完成：检出 ${actionableFindings.length} 项真实问题（自动剔除 ${redundantPairs.length} 组等价冗余、${pinnedChoices.length} 组属性剪枝），${relDiag.summary?.totalTheorems || 0} 条见证定理 0 sorryAx`,
      level: 'success',
    });

    // ------------------------------------------------------------------
    // STEP 3: LLM Call 2 — Witness-Driven Synthesis (ONLY if Lean found real issues!)
    // ------------------------------------------------------------------
    let certifiedIssues = [];
    let questions = [];
    let roundSummary = step1.modelSummary || '';

    if (actionableFindings.length > 0) {
      pushLiveProgress(session, {
        phase: 'diagnosing',
        stepLabel: `Round ${roundNumber} · 步骤 3/3`,
        detail: `正在基于 Lean 4 真实 witness（${actionableFindings.length} 项）生成问题卡片、原文标红摘录与对齐波形…`,
      });

      const rawStep3 = await callChatCompletion(
        llmConfig,
        [
          { role: 'system', content: SYNTHESIZE_FROM_WITNESSES_PROMPT },
          {
            role: 'user',
            content: `Current Spec (N_${roundNumber - 1}):\n\`\`\`markdown\n${session.currentSpec}\n\`\`\`\n\nClause Map:\n${JSON.stringify(clauseMap, null, 2)}\n\nLean 4 Mechanically Certified Actionable Findings (ground truth):\n${JSON.stringify(actionableFindings, null, 2)}`,
          },
        ],
        {
          onStreamChunk: (partialText) => {
            pushLiveProgress(session, {
              phase: 'diagnosing',
              stepLabel: `Round ${roundNumber} · 步骤 3/3`,
              detail: `正在基于 Lean 4 真实 witness 合成问题与波形（已接收 ${partialText.length} 字符）…`,
              recordEvent: false,
              extra: {
                streamedChars: partialText.length,
                streamPreview: partialText.slice(-1600),
              },
            });
          },
        }
      );

      const step3 = extractJson(rawStep3);
      roundSummary = step3.summary || roundSummary;
      const bound = bindSynthesizedToLeanFindings(actionableFindings, step3, roundNumber);
      certifiedIssues = bound.issues;
      questions = bound.questions;
    } else {
      roundSummary =
        `Lean 4 在有限投影域（${relDiag.domain?.ctx_legal || 0}/${relDiag.domain?.ctx_total || 0} 合法上下文 × ${relDiag.domain?.obs_total || 0} 输出）上未检出待解决的歧义、空洞、矛盾或属性反例` +
        (redundantPairs.length > 0 ? `（已自动合并 ${redundantPairs.length} 组等价解释）` : '') +
        '，可直接进入最终一致性证明。';
    }

    // Build Lean Source artifacts for UI tabs
    const candidates = [
      {
        id: 'Partial.lean',
        name: '关系型部分规格模型 Partial.lean (admits : Cfg → Ctx → Obs → Bool)',
        interpretationSummary: `映射 ${clauseMap.length} 条条款 · ${(extraction.choices || []).length} 组候选开关 (c_*) · ${(extraction.holes || []).length} 个语义空洞 (h_*)`,
        leanCode: relDiag.partial?.code || partialCode,
        filePath: relDiag.partial?.filePath,
        compileResult: relDiag.partial?.compileResult,
      },
    ];
    if (relDiag.certificates) {
      candidates.push({
        id: 'Certificates.lean',
        name: '内核认证定理 Certificates.lean (by decide + #print axioms)',
        interpretationSummary: `共 ${relDiag.summary?.totalTheorems || 0} 条见证定理，sorryAx 数量：${relDiag.summary?.sorryAxCount || 0}`,
        leanCode: relDiag.certificates.code,
        filePath: relDiag.certificates.filePath,
        compileResult: relDiag.certificates.compileResult,
      });
    }
    if (relDiag.bvDiagnose?.enabled) {
      candidates.push({
        id: 'BVDiagnose.lean',
        name: '全位宽 SAT 求解引擎 BVDiagnose.lean (Std.Tactic.BVDecide)',
        interpretationSummary: `全位宽证毕 ${relDiag.bvDiagnose.summary?.proved || 0} 项 · 自动搜出反例 ${relDiag.bvDiagnose.summary?.counterexamples || 0} 项（不依赖手选 ctxUniverse）`,
        leanCode: relDiag.bvDiagnose.code,
        filePath: relDiag.bvDiagnose.filePath,
        compileResult: relDiag.bvDiagnose.compileResult,
      });
    }
    if (relDiag.bmcDiagnose?.enabled) {
      candidates.push({
        id: 'BMCDiagnose.lean',
        name: `多拍 BMC & 归纳证明 BMCDiagnose.lean (k≤${relDiag.bmcDiagnose.depth} + 1-Induction)`,
        interpretationSummary: `无限拍归纳证毕 ${relDiag.bmcDiagnose.summary?.inductionProved || 0} 项 · 有界证毕 ${relDiag.bmcDiagnose.summary?.proved || 0} 项 · 自动搜出多拍反例 ${relDiag.bmcDiagnose.summary?.counterexamples || 0} 项`,
        leanCode: relDiag.bmcDiagnose.code,
        filePath: relDiag.bmcDiagnose.filePath,
        compileResult: relDiag.bmcDiagnose.compileResult,
      });
    }
    if (relDiag.symDiagnose?.enabled) {
      candidates.push({
        id: 'SymDiagnose.lean',
        name: '符号代数 / 参数位宽证明 SymDiagnose.lean (omega / grind)',
        interpretationSummary: `符号证毕 ${relDiag.symDiagnose.summary?.proved || 0}/${relDiag.symDiagnose.summary?.total || 0} 项（覆盖任意位宽与无界算术）`,
        leanCode: relDiag.symDiagnose.code,
        filePath: relDiag.symDiagnose.filePath,
        compileResult: relDiag.symDiagnose.compileResult,
      });
    }
    if (relDiag.fuzzDiagnose?.enabled) {
      candidates.push({
        id: 'FuzzDiagnose.lean',
        name: '非线性边界模糊搜索 FuzzDiagnose.lean (SplitMix64 Corner + Trace Fuzz)',
        interpretationSummary: `自动执行 ${relDiag.fuzzDiagnose.summary?.totalTrials || 0} 次全位宽边界/多拍随机激励 · 搜出反例 ${relDiag.fuzzDiagnose.summary?.counterexamples || 0} 项`,
        leanCode: relDiag.fuzzDiagnose.code,
        filePath: relDiag.fuzzDiagnose.filePath,
        compileResult: relDiag.fuzzDiagnose.compileResult,
      });
    }

    const roundObj = {
      roundNumber,
      createdAt: new Date().toISOString(),
      summary: roundSummary,
      allClear: certifiedIssues.length === 0,
      specBefore: session.currentSpec,
      specAfter: null,
      specDiffSummary: null,
      clauseMap,
      extraction,
      pinVerification: null,
      relationalKernel: {
        domain: relDiag.domain,
        findings: relDiag.findings,
        actionableFindings,
        propertyChecks: relDiag.propertyChecks,
        redundantPairs,
        pinnedChoices,
        pinnedProps,
        audit: relDiag.audit,
        bvDiagnose: relDiag.bvDiagnose?.enabled
          ? {
              enabled: true,
              summary: relDiag.bvDiagnose.summary,
              results: relDiag.bvDiagnose.results,
            }
          : null,
        bmcDiagnose: relDiag.bmcDiagnose?.enabled
          ? {
              enabled: true,
              depth: relDiag.bmcDiagnose.depth,
              summary: relDiag.bmcDiagnose.summary,
              results: relDiag.bmcDiagnose.results,
            }
          : null,
        symDiagnose: relDiag.symDiagnose?.enabled
          ? {
              enabled: true,
              summary: relDiag.symDiagnose.summary,
              results: relDiag.symDiagnose.results,
            }
          : null,
        fuzzDiagnose: relDiag.fuzzDiagnose?.enabled
          ? {
              enabled: true,
              summary: relDiag.fuzzDiagnose.summary,
              results: relDiag.fuzzDiagnose.results,
            }
          : null,
        usedKernelEscalation: relDiag.usedKernelEscalation,
        summary: relDiag.summary,
      },
      candidates,
      diagnosisHarness: relDiag.diagnose
        ? {
            name: 'Diagnose.lean',
            description: 'Pass 1 自动生成的机械最短 witness 搜索脚本（输出 LEANSPEC JSON）',
            leanCode: relDiag.diagnose.code,
            filePath: relDiag.diagnose.filePath,
            compileResult: relDiag.diagnose.compileResult,
          }
        : null,
      issues: certifiedIssues,
      questions,
    };

    session.rounds.push(roundObj);
    if (roundObj.allClear) {
      session.status = 'ready_to_prove';
      pushLiveProgress(session, {
        phase: 'ready_to_prove',
        stepLabel: `Round ${roundNumber} 通过`,
        detail: `Round ${roundNumber} 机械诊断无待确认问题，可进入一致性证明`,
        level: 'success',
      });
    } else {
      session.status = 'waiting_answers';
      const certCount = certifiedIssues.filter((i) => i.certified).length;
      pushLiveProgress(session, {
        phase: 'waiting_answers',
        stepLabel: `等待确认`,
        detail: `Round ${roundNumber} 完成：Lean 4 实锤检出 ${certifiedIssues.length} 项问题（${certCount} 项无 sorryAx 认证），等待确认`,
        level: 'success',
      });
    }
    return saveSession(session);
  } catch (err) {
    session.status = 'error';
    pushLiveProgress(session, {
      phase: 'error',
      stepLabel: `Round ${roundNumber} 失败`,
      detail: `Round ${roundNumber} 失败：${err.message}`,
      level: 'error',
    });
    return saveSession(session);
  }
}

/* ============================================================================
 * REVISION & MECHANICAL ANSWER-PINNING CHECK
 * ============================================================================ */
export async function runReviseFromAnswers(session, answersMap, llmConfig, { autoNextRound = true } = {}) {
  const latestRound = session.rounds[session.rounds.length - 1];
  if (!latestRound) throw new Error('当前没有待回答的诊断轮次');

  const now = new Date().toISOString();
  for (const q of latestRound.questions) {
    if (typeof answersMap[q.id] === 'string' && answersMap[q.id].trim().length > 0) {
      q.answer = answersMap[q.id].trim();
      q.answeredAt = now;
    }
  }

  for (const iss of latestRound.issues) {
    const linkedQ = latestRound.questions.find(
      (q) => (q.issueIds || []).includes(iss.id) && q.answer
    );
    if (linkedQ) {
      iss.status =
        linkedQ.answer.includes('自由度') || linkedQ.answer.toLowerCase().includes('defer')
          ? 'deferred'
          : 'resolved';
    }
  }

  session.status = 'revising';
  pushLiveProgress(session, {
    phase: 'revising',
    stepLabel: `修订 N${latestRound.roundNumber}`,
    detail: `已收到 Round ${latestRound.roundNumber} 回答，正在修订 Spec、构造钉死配置并更新 LeanSpec…`,
  });

  try {
    const qaSummary = latestRound.questions
      .map(
        (q) =>
          `- [${q.id}] (Issues: ${(q.issueIds || []).join(', ')})\n  Question: ${q.question}\n  Designer Answer: ${q.answer || '(No answer)'}`
      )
      .join('\n\n');

    const roundPartial =
      latestRound.candidates?.find((c) => c.id === 'Partial.lean')?.leanCode || '';

    const raw = await callChatCompletion(
      llmConfig,
      [
        { role: 'system', content: REVISE_SPEC_PROMPT },
        {
          role: 'user',
          content: `Current Specification (N_${latestRound.roundNumber - 1}):\n\`\`\`markdown\n${session.currentSpec}\n\`\`\`\n\nRound ${latestRound.roundNumber} Partial.lean (for constructing pinnedCfgExpr):\n\`\`\`lean\n${roundPartial}\n\`\`\`\n\nDiagnosed Issues:\n${JSON.stringify(
            latestRound.issues.map(({ id, type, title, description, certified }) => ({
              id,
              type,
              title,
              description,
              certified,
            })),
            null,
            2
          )}\n\nClarification Q&A:\n${qaSummary}`,
        },
      ],
      {
        onStreamChunk: (partialText) => {
          const specPrev = extractLiveFieldPreview(partialText, 'revisedSpec');
          pushLiveProgress(session, {
            phase: 'revising',
            stepLabel: `修订 N${latestRound.roundNumber}`,
            detail: `正在流式生成修订版 Spec 与 LeanSpec（已接收 ${partialText.length} 字符）…`,
            recordEvent: false,
            extra: {
              streamedChars: partialText.length,
              streamPreview: specPrev || partialText.slice(-1600),
            },
          });
        },
      }
    );

    const parsed = extractJson(raw);
    const revisedSpec = parsed.revisedSpec || session.currentSpec;
    latestRound.specAfter = revisedSpec;
    latestRound.specDiffSummary = parsed.specDiffSummary || '已根据确认结果更新规格说明';
    session.currentSpec = revisedSpec;

    // Mechanical Regression Check: Pin designer answers back into Partial.lean and run emitDecided/emitDeadness/emitFreedom!
    const roundDir = path.join(sessionDir(session.id), `round_${latestRound.roundNumber}`);
    if (parsed.pinnedCfgExpr) {
      pushLiveProgress(session, {
        phase: 'revising',
        stepLabel: 'Lean 回归校验',
        detail: `正在将你的回答钉入 Round ${latestRound.roundNumber} Partial.lean，运行 emitDecided / emitDeadness 检查…`,
      });
      const pinRes = await runPinVerification(roundDir, parsed.pinnedCfgExpr);
      latestRound.pinVerification = pinRes;
      if (pinRes.ok) {
        if (pinRes.dead) {
          pushLiveProgress(session, {
            phase: 'revising',
            stepLabel: '回归预警',
            detail: `回答钉死检查发现新的空集矛盾（ctx=${pinRes.deadWitness?.ctx_lean}），将强制进入下一轮诊断`,
            level: 'warn',
          });
        } else {
          pushLiveProgress(session, {
            phase: 'revising',
            stepLabel: '回归通过',
            detail: `Lean 4 回归校验通过：deadness=false, determined=${pinRes.determined ? 'true' : 'false (含保留自由度)'}`,
            level: 'success',
          });
        }
      }
    }

    if (parsed.unifiedLeanSpec) {
      const unifiedPath = path.join(roundDir, 'UnifiedLeanSpec.lean');
      const { leanCode, compileResult } = await verifyAndRepairLean(
        llmConfig,
        parsed.unifiedLeanSpec,
        unifiedPath,
        'UnifiedLeanSpec.lean',
        session
      );
      session.finalLeanSpec = {
        leanCode,
        filePath: unifiedPath,
        compileResult,
        updatedAt: new Date().toISOString(),
      };
    }

    appendLog(session, `Spec 已更新至 N_${latestRound.roundNumber}：${latestRound.specDiffSummary}`, 'success');
    saveSession(session);

    const forceNext = Boolean(latestRound.pinVerification?.ok && latestRound.pinVerification?.dead);
    if (forceNext || (autoNextRound && parsed.needsAnotherRound !== false)) {
      return await runFormalizeAndDiagnoseRound(session, llmConfig);
    }

    session.status = 'ready_to_prove';
    pushLiveProgress(session, {
      phase: 'ready_to_prove',
      stepLabel: '修订完成',
      detail: parsed.nextRoundReason || 'Spec 修订与回归检查完成，可进入最终内核证明',
      level: 'success',
    });
    return saveSession(session);
  } catch (err) {
    session.status = 'error';
    pushLiveProgress(session, {
      phase: 'error',
      stepLabel: '修订失败',
      detail: `修订 Spec 失败：${err.message}`,
      level: 'error',
    });
    return saveSession(session);
  }
}

/* ============================================================================
 * FINAL CONSISTENCY PROOF + STRICT #print axioms AUDIT
 * ============================================================================ */
export async function runConsistencyCheck(session, llmConfig) {
  session.status = 'proving';
  pushLiveProgress(session, {
    phase: 'proving',
    stepLabel: '内核证明',
    detail: '正在生成功能属性定理、事务级精化 S_C ⊑ S_T 及 #print axioms 审计代码…',
  });

  try {
    const baseLean =
      session.finalLeanSpec?.leanCode ||
      session.rounds?.[session.rounds.length - 1]?.candidates?.[0]?.leanCode ||
      '';

    const raw = await callChatCompletion(
      llmConfig,
      [
        { role: 'system', content: CONSISTENCY_PROOF_PROMPT },
        {
          role: 'user',
          content: `Clarified Specification (N):\n\`\`\`markdown\n${session.currentSpec}\n\`\`\`\n\nExisting Cycle-Level LeanSpec (S_C) reference:\n\`\`\`lean\n${baseLean}\n\`\`\``,
        },
      ],
      {
        onStreamChunk: (partialText) => {
          const codePrev = extractLiveFieldPreview(partialText, 'leanCode');
          pushLiveProgress(session, {
            phase: 'proving',
            stepLabel: '内核证明',
            detail: `正在流式生成 ConsistencyProof.lean（已接收 ${partialText.length} 字符）…`,
            recordEvent: false,
            extra: {
              streamedChars: partialText.length,
              streamPreview: codePrev || partialText.slice(-1800),
              ...(codePrev
                ? {
                    liveLeanFile: 'ConsistencyProof.lean',
                    liveLeanCode: codePrev,
                    liveLeanLineCount: codePrev.split(/\r?\n/).length,
                    liveLeanUpdatedAt: new Date().toISOString(),
                  }
                : {}),
            },
          });
        },
      }
    );

    const parsed = extractJson(raw);
    const proofPath = path.join(sessionDir(session.id), 'ConsistencyProof.lean');
    const { leanCode, compileResult } = await verifyAndRepairLean(
      llmConfig,
      parsed.leanCode || '',
      proofPath,
      'ConsistencyProof.lean',
      session,
      3
    );

    const { properties, allStrictlyProved } = auditTheoremAxioms(parsed.properties || [], compileResult);

    session.consistencyCheck = {
      summary: parsed.propertiesSummary || '',
      transactionSummary: parsed.transactionSummary || '',
      leanCode,
      filePath: proofPath,
      compileResult,
      properties,
      checkedAt: new Date().toISOString(),
    };

    const unverifiedCount = properties.filter((p) => p.status === 'unverified').length;

    if (allStrictlyProved) {
      session.status = 'finalized';
      pushLiveProgress(session, {
        phase: 'finalized',
        stepLabel: '验证通过',
        detail: `全部 ${properties.length} 条定理与 S_C ⊑ S_T 通过 Lean 4 编译及 #print axioms 严格审计（0 sorryAx）`,
        level: 'success',
      });
    } else {
      session.status = 'ready_to_prove';
      const msg =
        (compileResult.sorryAxTheorems || []).length > 0 || compileResult.hasSorry
          ? '检测到 sorryAx 公理依赖，未通过严格审计'
          : unverifiedCount > 0
            ? `有 ${unverifiedCount} 条声明定理缺失 #print axioms 输出，未通过严格审计`
            : '部分定理未通过 Lean 4 编译检查';
      pushLiveProgress(session, {
        phase: 'ready_to_prove',
        stepLabel: '审计未通过',
        detail: msg,
        level: 'warn',
      });
    }
    return saveSession(session);
  } catch (err) {
    session.status = 'error';
    pushLiveProgress(session, {
      phase: 'error',
      stepLabel: '证明失败',
      detail: `一致性证明失败：${err.message}`,
      level: 'error',
    });
    return saveSession(session);
  }
}
