import cors from 'cors';
import express from 'express';
import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  parseDocxSpecDocument,
  parsePdfSpecDocument,
  resolveUploadAssetPath,
} from './docParser.js';
import {
  cancelAgentProcess,
  detectLocalAgents,
  resolveActiveAgent,
  runLocalAgentTask,
} from './agentRunner.js';
import { ensureDemoSession } from './demoData.js';
import {
  auditTheoremAxioms,
  ensureLeanSpecCore,
  getLeanStatus,
  runLeanCode,
  runPinVerification,
  runRelationalDiagnosis,
} from './leanRunner.js';
import {
  attachCertificatesToIssues,
  callChatCompletion,
  runConsistencyCheck,
  runFormalizeAndDiagnoseRound,
  runReviseFromAnswers,
} from './llmEngine.js';
import {
  appendLog,
  createSession,
  deleteSession,
  listSessions,
  loadAgentConfig,
  loadLlmConfig,
  loadSession,
  saveLlmConfig,
  saveSession,
  sessionBus,
  sessionDir,
  writePendingAgentTask,
} from './sessionStore.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT_DIR = path.resolve(__dirname, '..');
const PORT = Number(process.env.PORT || 3847);
const HOST = process.env.HOST || '127.0.0.1';

const app = express();
app.use(cors());
app.use(express.json({ limit: '25mb' }));

// Track running async jobs per session to avoid duplicate concurrent runs
const activeJobs = new Set();

app.get('/api/health', async (req, res) => {
  const forceRefresh = req.query.refresh === '1';
  const [lean, agents] = await Promise.all([
    getLeanStatus({ forceRefresh }),
    detectLocalAgents({ forceRefresh }),
  ]);
  const cfg = loadLlmConfig();
  const agentConfig = cfg.agent || {};
  const activeAgent = resolveActiveAgent(agentConfig, agents);
  res.json({
    ok: true,
    lean,
    agents,
    agentConfig,
    activeAgent,
    llmConfigured: Boolean(
      cfg.apiKey?.trim() ||
        cfg.baseUrl?.includes('localhost') ||
        cfg.baseUrl?.includes('127.0.0.1')
    ),
    model: cfg.model,
    baseUrl: cfg.baseUrl,
  });
});

app.get('/api/agents', async (_req, res) => {
  const agents = await detectLocalAgents({ forceRefresh: true });
  const agentConfig = loadAgentConfig();
  res.json({ ok: true, agents, agentConfig, activeAgent: resolveActiveAgent(agentConfig, agents) });
});

app.get('/api/config', async (_req, res) => {
  const cfg = loadLlmConfig();
  const agents = await detectLocalAgents();
  res.json({
    baseUrl: cfg.baseUrl || 'https://api.openai.com/v1',
    model: cfg.model || 'gpt-4o',
    temperature: typeof cfg.temperature === 'number' ? cfg.temperature : 0.2,
    hasApiKey: Boolean(cfg.apiKey?.trim()),
    apiKeyMasked: cfg.apiKey ? `${cfg.apiKey.slice(0, 4)}••••${cfg.apiKey.slice(-4)}` : '',
    agent: cfg.agent || {},
    agents,
    activeAgent: resolveActiveAgent(cfg.agent || {}, agents),
  });
});

app.put('/api/config', async (req, res) => {
  const prev = loadLlmConfig();
  const { baseUrl, apiKey, model, temperature, agent } = req.body || {};
  const next = saveLlmConfig({
    baseUrl: typeof baseUrl === 'string' && baseUrl.trim() ? baseUrl.trim() : prev.baseUrl,
    apiKey:
      typeof apiKey === 'string' && apiKey.trim() && !apiKey.includes('••••')
        ? apiKey.trim()
        : apiKey === ''
          ? ''
          : prev.apiKey,
    model: typeof model === 'string' && model.trim() ? model.trim() : prev.model,
    temperature: typeof temperature === 'number' ? temperature : prev.temperature,
    agent: agent && typeof agent === 'object' ? agent : prev.agent,
  });
  const agents = await detectLocalAgents();
  res.json({
    ok: true,
    baseUrl: next.baseUrl,
    model: next.model,
    temperature: next.temperature,
    hasApiKey: Boolean(next.apiKey?.trim()),
    apiKeyMasked: next.apiKey ? `${next.apiKey.slice(0, 4)}••••${next.apiKey.slice(-4)}` : '',
    agent: next.agent,
    agents,
    activeAgent: resolveActiveAgent(next.agent, agents),
  });
});

app.post('/api/config/test', async (req, res) => {
  const saved = loadLlmConfig();
  const body = req.body || {};
  const testCfg = {
    baseUrl: body.baseUrl?.trim() || saved.baseUrl,
    apiKey:
      body.apiKey && !body.apiKey.includes('••••') ? body.apiKey.trim() : saved.apiKey,
    model: body.model?.trim() || saved.model,
    temperature: 0,
  };
  try {
    const reply = await callChatCompletion(
      testCfg,
      [{ role: 'user', content: 'Reply with ONLY the word OK.' }],
      { jsonMode: false }
    );
    res.json({ ok: true, reply: reply.trim().slice(0, 60) });
  } catch (err) {
    res.status(400).json({ ok: false, error: err.message });
  }
});

// Live Lean 4 compiler check endpoint (supports import LeanSpecCore and import Partial)
app.post('/api/lean/check', async (req, res) => {
  const { code, sessionId, filename = 'Scratch.lean', roundNumber } = req.body || {};
  if (typeof code !== 'string') {
    return res.status(400).json({ ok: false, error: 'Missing code' });
  }
  const safeName = filename.replace(/[^a-zA-Z0-9._-]/g, '_');
  const session = sessionId ? loadSession(sessionId) : null;
  const rNum = roundNumber || session?.rounds?.length || 1;
  const roundPath = sessionId ? path.join(sessionDir(sessionId), `round_${rNum}`) : null;
  const targetDir = sessionId
    ? path.join(sessionDir(sessionId), 'live_checks')
    : path.join(sessionDir('.scratch'));
  const filePath = path.join(targetDir, safeName.endsWith('.lean') ? safeName : `${safeName}.lean`);

  const result = await runLeanCode(code, filePath, {
    extraLeanPaths: roundPath ? [roundPath] : [],
  });
  res.json(result);
});

// Serve extracted PDF/DOCX images & rendered pages for inline Spec display
app.get('/api/uploads/:uploadId/:filename', (req, res) => {
  const abs = resolveUploadAssetPath(req.params.uploadId, req.params.filename);
  if (!abs) return res.status(404).json({ error: 'Asset not found' });
  res.setHeader('Cache-Control', 'public, max-age=86400');
  res.sendFile(abs);
});

// Parse uploaded Spec documents (.pdf / .docx / .md / .txt / .spec) with image, table & layout extraction
app.post('/api/parse-spec-file', async (req, res) => {
  const { filename = 'spec.txt', base64 = '' } = req.body || {};
  if (!base64) {
    return res.status(400).json({ error: '未收到文件内容' });
  }
  const ext = path.extname(filename).toLowerCase();
  const baseTitle = path.basename(filename, ext).slice(0, 64);
  const buffer = Buffer.from(base64, 'base64');

  try {
    if (ext === '.pdf') {
      const parsed = await parsePdfSpecDocument(buffer, baseTitle);
      if (!parsed.ok) {
        return res.status(422).json({
          error: '未能从该 PDF 中提取到有效文本或页面图像',
        });
      }
      return res.json(parsed);
    }

    if (ext === '.docx') {
      const parsed = await parseDocxSpecDocument(buffer, baseTitle);
      if (!parsed.ok) {
        return res.status(422).json({ error: '该 Word 文档内容为空，未能提取到文本或配图' });
      }
      return res.json(parsed);
    }

    if (ext === '.doc') {
      return res.status(400).json({
        error: '暂不支持旧版二进制 .doc 格式，请在 Word 中另存为 .docx 或 .pdf 后直接上传',
      });
    }

    const text = buffer.toString('utf8').replace(/^\uFEFF/, '').trim();
    if (!text) {
      return res.status(422).json({ error: '文件内容为空' });
    }
    return res.json({
      ok: true,
      title: baseTitle,
      text,
      assets: [],
      meta: { ext: ext || '.txt', pages: null, chars: text.length, imageCount: 0 },
    });
  } catch (err) {
    return res.status(500).json({ error: `解析文档失败：${err.message}` });
  }
});

// Sessions CRUD
app.get('/api/sessions', async (_req, res) => {
  await ensureDemoSession();
  res.json({ sessions: listSessions() });
});

app.post('/api/sessions', async (req, res) => {
  const { title, spec, mode = 'api', autoStart = false, assets = [] } = req.body || {};
  if (!spec || !spec.trim()) {
    return res.status(400).json({ error: '请提供硬件 Spec 内容' });
  }
  const session = createSession({ title, spec: spec.trim(), mode, assets });

  if (autoStart) {
    if (mode === 'agent') {
      dispatchAgentAction(session, 'formalize_and_diagnose');
    } else if (!activeJobs.has(session.id)) {
      activeJobs.add(session.id);
      const cfg = loadLlmConfig();
      runFormalizeAndDiagnoseRound(session, cfg).finally(() => activeJobs.delete(session.id));
    }
  }

  res.status(201).json({ session: loadSession(session.id) });
});

app.get('/api/sessions/:id', (req, res) => {
  const session = loadSession(req.params.id);
  if (!session) return res.status(404).json({ error: 'Session not found' });
  res.json({ session });
});

app.patch('/api/sessions/:id', (req, res) => {
  const session = loadSession(req.params.id);
  if (!session) return res.status(404).json({ error: 'Session not found' });

  const { title, mode, currentSpec } = req.body || {};
  if (typeof title === 'string' && title.trim()) session.title = title.trim();
  if (mode === 'api' || mode === 'agent') {
    session.mode = mode;
    appendLog(session, `切换协作模式为：${mode === 'api' ? 'LLM API 自动驱动' : 'Agent 协作工作台'}`);
  }
  if (typeof currentSpec === 'string' && currentSpec.trim()) {
    session.currentSpec = currentSpec;
    appendLog(session, '设计者手动编辑了当前 Spec 内容');
  }
  saveSession(session);
  res.json({ session });
});

app.delete('/api/sessions/:id', (req, res) => {
  deleteSession(req.params.id);
  res.json({ ok: true });
});

// SSE live stream for a session
app.get('/api/sessions/:id/events', (req, res) => {
  const { id } = req.params;
  res.setHeader('Content-Type', 'text/event-stream');
  res.setHeader('Cache-Control', 'no-cache');
  res.setHeader('Connection', 'keep-alive');
  res.flushHeaders?.();

  const current = loadSession(id);
  if (current) {
    res.write(`event: session\ndata: ${JSON.stringify(current)}\n\n`);
  }

  const onUpdate = (payload) => {
    if (payload.id === id) {
      res.write(`event: session\ndata: ${JSON.stringify(payload.session)}\n\n`);
    }
  };
  const onDelete = (payload) => {
    if (payload.id === id) {
      res.write(`event: deleted\ndata: ${JSON.stringify({ id })}\n\n`);
    }
  };

  sessionBus.on('update', onUpdate);
  sessionBus.on('delete', onDelete);

  const heartbeat = setInterval(() => {
    res.write(': ping\n\n');
  }, 20000);

  req.on('close', () => {
    clearInterval(heartbeat);
    sessionBus.off('update', onUpdate);
    sessionBus.off('delete', onDelete);
  });
});

// Cancel a running local Coding Agent task
app.post('/api/sessions/:id/cancel', (req, res) => {
  const session = loadSession(req.params.id);
  if (!session) return res.status(404).json({ error: 'Session not found' });
  const killed = cancelAgentProcess(session.id);
  activeJobs.delete(session.id);
  if (!killed && ['formalizing', 'diagnosing', 'revising', 'proving'].includes(session.status)) {
    session.status = session.rounds?.length > 0 ? 'waiting_answers' : 'idle';
    session.statusMessage = '已中止当前任务';
    saveSession(session);
  }
  res.json({ ok: true, killed, session: loadSession(session.id) });
});

function dispatchAgentAction(session, action, extra = {}) {
  const agentConfig = loadAgentConfig();
  const taskPath = writePendingAgentTask(session, action, extra);

  if (agentConfig.provider === 'manual') {
    session.status = 'waiting_agent';
    session.statusMessage = `手动 Agent 协作模式：已写入 PENDING_AGENT_TASK.md，等待外部 Agent 推送`;
    appendLog(session, `已生成手动 Agent 任务（${taskPath}）`);
    saveSession(session);
    return;
  }

  if (activeJobs.has(session.id)) return;
  activeJobs.add(session.id);
  runLocalAgentTask(session, action, agentConfig, {
    extra,
    commitPayload: (sess, payload) => commitAgentPayload(sess, payload),
  }).finally(() => activeJobs.delete(session.id));
}

// Start a new Formalize + Diagnose round
app.post('/api/sessions/:id/start', (req, res) => {
  const session = loadSession(req.params.id);
  if (!session) return res.status(404).json({ error: 'Session not found' });

  if (activeJobs.has(session.id)) {
    return res.status(409).json({ error: '该会话当前已有运行中的任务' });
  }

  if (session.mode === 'agent') {
    dispatchAgentAction(session, 'formalize_and_diagnose');
    return res.json({ session: loadSession(session.id), started: true });
  }

  activeJobs.add(session.id);
  const cfg = loadLlmConfig();
  runFormalizeAndDiagnoseRound(session, cfg).finally(() => activeJobs.delete(session.id));
  res.json({ session: loadSession(session.id), started: true });
});

// Submit designer answers for the latest round and revise spec
app.post('/api/sessions/:id/answer', (req, res) => {
  const session = loadSession(req.params.id);
  if (!session) return res.status(404).json({ error: 'Session not found' });

  const { answers = {}, autoNextRound = true } = req.body || {};
  const latestRound = session.rounds[session.rounds.length - 1];
  if (!latestRound) {
    return res.status(400).json({ error: '当前没有待回答的诊断轮次' });
  }

  if (activeJobs.has(session.id)) {
    return res.status(409).json({ error: '该会话当前已有运行中的任务' });
  }

  if (session.mode === 'agent') {
    const now = new Date().toISOString();
    for (const q of latestRound.questions) {
      if (typeof answers[q.id] === 'string' && answers[q.id].trim()) {
        q.answer = answers[q.id].trim();
        q.answeredAt = now;
      }
    }
    for (const iss of latestRound.issues) {
      const linkedQ = latestRound.questions.find(
        (q) => (q.issueIds || []).includes(iss.id) && q.answer
      );
      if (linkedQ) {
        iss.status = linkedQ.answer.includes('自由度') ? 'deferred' : 'resolved';
      }
    }
    saveSession(session);
    dispatchAgentAction(session, 'revise_and_diagnose', {
      note: autoNextRound
        ? '请根据上述 Designer Answer 修订 Spec，生成 N_{k+1}、pinnedCfgExpr 与 UnifiedLeanSpec。'
        : '请根据上述 Designer Answer 修订 Spec，生成 N_{k+1}、pinnedCfgExpr 与 UnifiedLeanSpec。',
    });
    return res.json({ session: loadSession(session.id), started: true });
  }

  activeJobs.add(session.id);
  const cfg = loadLlmConfig();
  runReviseFromAnswers(session, answers, cfg, { autoNextRound }).finally(() =>
    activeJobs.delete(session.id)
  );
  res.json({ session: loadSession(session.id), started: true });
});

// Trigger consistency check & transaction-level abstraction
app.post('/api/sessions/:id/prove', (req, res) => {
  const session = loadSession(req.params.id);
  if (!session) return res.status(404).json({ error: 'Session not found' });

  if (activeJobs.has(session.id)) {
    return res.status(409).json({ error: '该会话当前已有运行中的任务' });
  }

  if (session.mode === 'agent') {
    dispatchAgentAction(session, 'consistency_proof');
    return res.json({ session: loadSession(session.id), started: true });
  }

  activeJobs.add(session.id);
  const cfg = loadLlmConfig();
  runConsistencyCheck(session, cfg).finally(() => activeJobs.delete(session.id));
  res.json({ session: loadSession(session.id), started: true });
});

async function commitAgentPayload(session, payload = {}) {
  const {
    revisedSpec,
    specDiffSummary,
    pinnedCfgExpr,
    newRound,
    finalLeanSpec,
    consistencyCheck,
    status,
    statusMessage,
    logMessage,
  } = payload;

  if (revisedSpec && session.rounds.length > 0) {
    const prevRound = session.rounds[session.rounds.length - 1];
    prevRound.specAfter = revisedSpec;
    if (specDiffSummary) prevRound.specDiffSummary = specDiffSummary;
    if (pinnedCfgExpr) {
      const prevDir = path.join(sessionDir(session.id), `round_${prevRound.roundNumber}`);
      prevRound.pinVerification = await runPinVerification(prevDir, pinnedCfgExpr);
    }
    session.currentSpec = revisedSpec;
  }

  if (newRound) {
    const roundNumber = newRound.roundNumber || session.rounds.length + 1;
    const roundDir = path.join(sessionDir(session.id), `round_${roundNumber}`);
    let candidates = [];
    let diagnosisHarness = newRound.diagnosisHarness || null;
    let relationalKernel = newRound.relationalKernel || null;
    let issues = newRound.issues || [];

    // Official relational Partial.lean path: automatically runs Pass 1 + Pass 2 + #print axioms!
    if (newRound.partialLean && newRound.extraction) {
      const relDiag = await runRelationalDiagnosis(
        newRound.partialLean,
        newRound.extraction,
        roundDir
      );
      candidates.push({
        id: 'Partial.lean',
        name: '关系型部分规格 Partial.lean (admits : Cfg → Ctx → Obs → Bool)',
        interpretationSummary: `含 ${(newRound.extraction.choices || []).length} 组候选解释与 ${(newRound.extraction.holes || []).length} 个语义空洞`,
        leanCode: relDiag.partial?.code || newRound.partialLean,
        filePath: relDiag.partial?.filePath,
        compileResult: relDiag.partial?.compileResult,
      });
      if (relDiag.certificates) {
        candidates.push({
          id: 'Certificates.lean',
          name: '内核认证证书 Certificates.lean (by decide + #print axioms)',
          interpretationSummary: `共 ${relDiag.summary?.totalTheorems || 0} 条见证定理，sorryAx = ${relDiag.summary?.sorryAxCount || 0}`,
          leanCode: relDiag.certificates.code,
          filePath: relDiag.certificates.filePath,
          compileResult: relDiag.certificates.compileResult,
        });
      }
      if (relDiag.bvDiagnose?.enabled) {
        candidates.push({
          id: 'BVDiagnose.lean',
          name: '全位宽 SAT 求解引擎 BVDiagnose.lean (Std.Tactic.BVDecide)',
          interpretationSummary: `全位宽证毕 ${relDiag.bvDiagnose.summary?.proved || 0} 项 · 自动搜出反例 ${relDiag.bvDiagnose.summary?.counterexamples || 0} 项`,
          leanCode: relDiag.bvDiagnose.code,
          filePath: relDiag.bvDiagnose.filePath,
          compileResult: relDiag.bvDiagnose.compileResult,
        });
      }
      if (relDiag.bmcDiagnose?.enabled) {
        candidates.push({
          id: 'BMCDiagnose.lean',
          name: `多拍 BMC & 归纳证明 BMCDiagnose.lean (k≤${relDiag.bmcDiagnose.depth} + 1-Induction)`,
          interpretationSummary: `无限拍归纳证毕 ${relDiag.bmcDiagnose.summary?.inductionProved || 0} 项 · 有界证毕 ${relDiag.bmcDiagnose.summary?.proved || 0} 项 · 多拍反例 ${relDiag.bmcDiagnose.summary?.counterexamples || 0} 项`,
          leanCode: relDiag.bmcDiagnose.code,
          filePath: relDiag.bmcDiagnose.filePath,
          compileResult: relDiag.bmcDiagnose.compileResult,
        });
      }
      if (relDiag.symDiagnose?.enabled) {
        candidates.push({
          id: 'SymDiagnose.lean',
          name: '符号代数 / 参数位宽证明 SymDiagnose.lean (omega / grind)',
          interpretationSummary: `符号证毕 ${relDiag.symDiagnose.summary?.proved || 0}/${relDiag.symDiagnose.summary?.total || 0} 项`,
          leanCode: relDiag.symDiagnose.code,
          filePath: relDiag.symDiagnose.filePath,
          compileResult: relDiag.symDiagnose.compileResult,
        });
      }
      if (relDiag.fuzzDiagnose?.enabled) {
        candidates.push({
          id: 'FuzzDiagnose.lean',
          name: '非线性边界模糊搜索 FuzzDiagnose.lean (Corner + Trace Fuzz)',
          interpretationSummary: `自动执行 ${relDiag.fuzzDiagnose.summary?.totalTrials || 0} 次激励 · 搜出反例 ${relDiag.fuzzDiagnose.summary?.counterexamples || 0} 项`,
          leanCode: relDiag.fuzzDiagnose.code,
          filePath: relDiag.fuzzDiagnose.filePath,
          compileResult: relDiag.fuzzDiagnose.compileResult,
        });
      }
      if (relDiag.diagnose) {
        diagnosisHarness = {
          name: 'Diagnose.lean',
          description: 'Pass 1 机械最短 witness 搜索脚本（输出 LEANSPEC JSON）',
          leanCode: relDiag.diagnose.code,
          filePath: relDiag.diagnose.filePath,
          compileResult: relDiag.diagnose.compileResult,
        };
      }
      if (relDiag.ok) {
        relationalKernel = {
          domain: relDiag.domain,
          findings: relDiag.findings,
          actionableFindings: relDiag.actionableFindings,
          propertyChecks: relDiag.propertyChecks,
          redundantPairs: relDiag.redundantPairs || [],
          pinnedChoices: relDiag.pinnedChoices || [],
          pinnedProps: (relDiag.propertyChecks || []).filter((p) =>
            (p.pinChecks || []).some((pc) => pc.status === 'pinning')
          ),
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
        };
        issues = attachCertificatesToIssues(issues, relDiag);
      }
    } else {
      for (let i = 0; i < (newRound.candidates || []).length; i++) {
        const c = newRound.candidates[i];
        const safeId = (c.id || `S${i + 1}`).replace(/[^a-zA-Z0-9_-]/g, '');
        const fp = path.join(roundDir, `Candidate_${safeId}.lean`);
        const compileResult =
          c.compileResult || (c.leanCode ? await runLeanCode(c.leanCode, fp) : null);
        candidates.push({
          ...c,
          id: safeId,
          filePath: fp,
          compileResult,
        });
      }
      if (diagnosisHarness?.leanCode && !diagnosisHarness.compileResult) {
        const fp = path.join(roundDir, 'Diagnosis.lean');
        diagnosisHarness = {
          ...diagnosisHarness,
          filePath: fp,
          compileResult: await runLeanCode(diagnosisHarness.leanCode, fp),
        };
      }
    }

    session.rounds.push({
      roundNumber,
      createdAt: new Date().toISOString(),
      summary: newRound.summary || '',
      allClear: Boolean(newRound.allClear),
      specBefore: newRound.specBefore || session.currentSpec,
      specAfter: newRound.specAfter || null,
      specDiffSummary: newRound.specDiffSummary || null,
      clauseMap: Array.isArray(newRound.clauseMap) ? newRound.clauseMap : [],
      extraction: newRound.extraction || null,
      pinVerification: newRound.pinVerification || null,
      relationalKernel,
      candidates,
      diagnosisHarness,
      issues,
      questions: newRound.questions || [],
    });
  }

  if (finalLeanSpec?.leanCode) {
    const fp = path.join(sessionDir(session.id), 'FinalLeanSpec.lean');
    const compileResult =
      finalLeanSpec.compileResult || (await runLeanCode(finalLeanSpec.leanCode, fp));
    session.finalLeanSpec = {
      leanCode: finalLeanSpec.leanCode,
      filePath: fp,
      compileResult,
      updatedAt: new Date().toISOString(),
    };
  }

  if (consistencyCheck?.leanCode) {
    const fp = path.join(sessionDir(session.id), 'ConsistencyProof.lean');
    const compileResult =
      consistencyCheck.compileResult || (await runLeanCode(consistencyCheck.leanCode, fp));
    const { properties: auditedProps, allStrictlyProved } = auditTheoremAxioms(
      consistencyCheck.properties || [],
      compileResult
    );
    session.consistencyCheck = {
      ...consistencyCheck,
      filePath: fp,
      compileResult,
      properties: auditedProps,
      checkedAt: new Date().toISOString(),
    };
    if (status === 'finalized' && !allStrictlyProved) {
      session.status = 'ready_to_prove';
      session.statusMessage = '定理未全部通过 #print axioms 无 sorryAx 严格审计，暂不冻结';
    }
  }

  if (status && !(status === 'finalized' && session.status === 'ready_to_prove')) {
    session.status = status;
  }
  if (statusMessage) session.statusMessage = statusMessage;
  if (logMessage) appendLog(session, logMessage, 'success');

  saveSession(session);
  return session;
}

// Agent Collaboration Push Endpoint: lets a local coding agent push verified Lean rounds directly to the UI
app.post('/api/sessions/:id/agent-push', async (req, res) => {
  const session = loadSession(req.params.id);
  if (!session) return res.status(404).json({ error: 'Session not found' });
  const updated = await commitAgentPayload(session, req.body || {});
  res.json({ ok: true, session: updated });
});

// Serve built frontend in production / Electron
const distDir = process.env.LEAN4DV_DIST_DIR
  ? path.resolve(process.env.LEAN4DV_DIST_DIR)
  : path.join(ROOT_DIR, 'dist');
if (existsSync(distDir)) {
  app.use(express.static(distDir));
  app.get('*', (req, res, next) => {
    if (req.path.startsWith('/api/')) return next();
    res.sendFile(path.join(distDir, 'index.html'));
  });
}

export async function startServer({ preferredPort = PORT, host = HOST } = {}) {
  const core = await ensureLeanSpecCore();
  const lean = await getLeanStatus({ forceRefresh: true });
  await ensureDemoSession();

  // Recover any orphaned running sessions left over from a previous server restart
  for (const meta of listSessions()) {
    if (['formalizing', 'diagnosing', 'revising', 'proving'].includes(meta.status)) {
      const s = loadSession(meta.id);
      if (s && !activeJobs.has(s.id)) {
        s.status = s.rounds?.length > 0 ? 'waiting_answers' : 'idle';
        s.statusMessage = '上次后台服务重启导致任务中断，请重新点击开始检查';
        saveSession(s);
      }
    }
  }

  const tryListen = (portToTry) =>
    new Promise((resolve, reject) => {
      const srv = app.listen(portToTry, host, () => {
        const addr = srv.address();
        resolve({ server: srv, port: typeof addr === 'object' ? addr.port : portToTry });
      });
      srv.on('error', reject);
    });

  let bound;
  try {
    bound = await tryListen(preferredPort);
  } catch (err) {
    if (err?.code === 'EADDRINUSE') {
      bound = await tryListen(0);
    } else {
      throw err;
    }
  }

  const displayHost = host === '0.0.0.0' ? '127.0.0.1' : host;
  const url = `http://${displayHost}:${bound.port}`;
  console.log(`[LeanHardware Stage 1 Server] ${url} (bind: ${host}:${bound.port})`);
  console.log(
    `[Lean 4 Status] ${lean.available ? `READY (${lean.version}) @ ${lean.binary}` : 'NOT FOUND YET'} | LeanSpecCore: ${core.ok ? 'READY' : core.error}`
  );
  return { ...bound, url, lean, core };
}

const isDirectEntry =
  process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);

if (isDirectEntry) {
  startServer({ preferredPort: PORT });
}
