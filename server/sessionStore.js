import { EventEmitter } from 'node:events';
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  rmSync,
  watch,
  writeFileSync,
} from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { v4 as uuidv4 } from 'uuid';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
export const ROOT_DIR = path.resolve(__dirname, '..');
export const SESSIONS_DIR = process.env.LEAN4DV_SESSIONS_DIR
  ? path.resolve(process.env.LEAN4DV_SESSIONS_DIR)
  : path.join(ROOT_DIR, 'sessions');
export const CONFIG_PATH = path.join(SESSIONS_DIR, '.llm-config.json');

mkdirSync(SESSIONS_DIR, { recursive: true });

export const sessionBus = new EventEmitter();
sessionBus.setMaxListeners(100);

const watchers = new Map();

export function sessionDir(id) {
  return path.join(SESSIONS_DIR, id);
}

export function sessionFile(id) {
  return path.join(sessionDir(id), 'session.json');
}

export function ensureWatchSession(id) {
  if (watchers.has(id)) return;
  const dir = sessionDir(id);
  if (!existsSync(dir)) return;

  let debounceTimer = null;
  try {
    const watcher = watch(dir, (eventType, filename) => {
      if (filename === 'session.json') {
        clearTimeout(debounceTimer);
        debounceTimer = setTimeout(() => {
          const data = loadSession(id);
          if (data) {
            sessionBus.emit('update', { id, session: data });
          }
        }, 120);
      }
    });
    watchers.set(id, watcher);
  } catch {
    // ignore watch error
  }
}

export function listSessions() {
  if (!existsSync(SESSIONS_DIR)) return [];
  const entries = readdirSync(SESSIONS_DIR, { withFileTypes: true });
  const results = [];

  for (const entry of entries) {
    if (!entry.isDirectory() || entry.name.startsWith('.')) continue;
    const fp = sessionFile(entry.name);
    if (!existsSync(fp)) continue;
    try {
      const s = JSON.parse(readFileSync(fp, 'utf8'));
      const latestRound = s.rounds?.[s.rounds.length - 1];
      const openIssues = (latestRound?.issues || []).filter((i) => i.status === 'open').length;
      const totalIssues = (s.rounds || []).reduce((acc, r) => acc + (r.issues?.length || 0), 0);
      results.push({
        id: s.id,
        title: s.title,
        mode: s.mode,
        status: s.status,
        roundCount: s.rounds?.length || 0,
        openIssues,
        totalIssues,
        isDemo: Boolean(s.isDemo),
        createdAt: s.createdAt,
        updatedAt: s.updatedAt,
      });
    } catch {
      // skip corrupted
    }
  }

  return results.sort((a, b) => new Date(b.updatedAt) - new Date(a.updatedAt));
}

export function loadSession(id) {
  const fp = sessionFile(id);
  if (!existsSync(fp)) return null;
  try {
    const data = JSON.parse(readFileSync(fp, 'utf8'));
    ensureWatchSession(id);
    return data;
  } catch {
    return null;
  }
}

export function saveSession(session) {
  const dir = sessionDir(session.id);
  mkdirSync(dir, { recursive: true });
  session.updatedAt = new Date().toISOString();
  writeFileSync(sessionFile(session.id), JSON.stringify(session, null, 2), 'utf8');
  ensureWatchSession(session.id);
  sessionBus.emit('update', { id: session.id, session });
  return session;
}

export function deleteSession(id) {
  const watcher = watchers.get(id);
  if (watcher) {
    watcher.close();
    watchers.delete(id);
  }
  const dir = sessionDir(id);
  if (existsSync(dir)) {
    rmSync(dir, { recursive: true, force: true });
  }
  sessionBus.emit('delete', { id });
}

export function createSession({ title, spec, mode = 'api', id = null, isDemo = false, assets = [] }) {
  const sessionId = id || `spec-${uuidv4().slice(0, 8)}`;
  const now = new Date().toISOString();
  const session = {
    id: sessionId,
    title: title?.trim() || inferTitleFromSpec(spec),
    mode,
    status: 'idle',
    statusMessage: '已创建会话，等待开始 Stage 1 形式化分析',
    originalSpec: spec,
    currentSpec: spec,
    assets: Array.isArray(assets) ? assets : [],
    rounds: [],
    finalLeanSpec: null,
    consistencyCheck: null,
    transactionModel: null,
    logs: [
      {
        at: now,
        level: 'info',
        message: `创建 Stage 1 会话（模式：${mode === 'api' ? 'LLM API 自动驱动' : 'Agent 协作工作台'}）`,
      },
    ],
    isDemo,
    createdAt: now,
    updatedAt: now,
  };
  return saveSession(session);
}

export function appendLog(session, message, level = 'info') {
  session.logs = session.logs || [];
  session.logs.push({
    at: new Date().toISOString(),
    level,
    message,
  });
  if (session.logs.length > 200) {
    session.logs = session.logs.slice(-200);
  }
}

export function writePendingAgentTask(session, action, extra = {}) {
  const dir = sessionDir(session.id);
  mkdirSync(dir, { recursive: true });
  const taskPath = path.join(dir, 'PENDING_AGENT_TASK.md');
  const latestRound = session.rounds[session.rounds.length - 1];

  const lines = [
    `# Pending Stage 1 Agent Task`,
    ``,
    `- **Session ID**: \`${session.id}\``,
    `- **Title**: ${session.title}`,
    `- **Requested Action**: \`${action}\``,
    `- **Session JSON**: \`${sessionFile(session.id)}\``,
    `- **Timestamp**: ${new Date().toISOString()}`,
    ``,
    `## Current Specification ($N_${session.rounds.length}$)`,
    `\`\`\`markdown`,
    session.currentSpec,
    `\`\`\``,
  ];

  if (latestRound && latestRound.questions?.length > 0) {
    lines.push('', `## Latest Round (${latestRound.roundNumber}) Q&A`);
    for (const q of latestRound.questions) {
      lines.push(`- **Q (${q.id})**: ${q.question}`);
      lines.push(`  - **Designer Answer**: ${q.answer || '(unanswered)'}`);
    }
  }

  if (extra.note) {
    lines.push('', `## Additional Note`, extra.note);
  }

  lines.push(
    '',
    `## Recommended 2-Stage Workflow (Lean-First)`,
    `1. Decompose $N_k$ into \`clauseMap\` and author \`Partial.lean\` (importing \`LeanSpecCore\`).`,
    `2. Run Lean 4 Pass 1/2 (\`Diagnose.lean\` + \`Certificates.lean\`) FIRST; only generate \`issues\`, waveforms (\`trace\`), and \`questions\` from real Lean-certified witnesses.`,
    `3. When revising from answers, include \`pinnedCfgExpr\` so the backend automatically runs \`PinCheck.lean\` (\`emitDecided\` / \`emitDeadness\`).`,
    `4. For final \`ConsistencyProof.lean\`, append \`#print axioms <thm>\` after EVERY theorem listed in \`properties\`.`,
    '',
    `## How to Push Results Back to UI`,
    `Either edit \`session.json\` directly (live-watched via SSE) or POST to:`,
    `\`http://127.0.0.1:3847/api/sessions/${session.id}/agent-push\``
  );

  writeFileSync(taskPath, lines.join('\n'), 'utf8');
  return taskPath;
}

export function inferTitleFromSpec(spec = '') {
  const firstHeading = spec
    .split(/\r?\n/)
    .map((l) => l.trim())
    .find((l) => l.length > 0);
  if (!firstHeading) return 'Untitled Hardware Spec';
  return firstHeading.replace(/^#+\s*/, '').slice(0, 48);
}

const DEFAULT_AGENT_CONFIG = {
  provider: 'auto', // 'auto' | 'claude' | 'codex' | 'opencode' | 'agy' | 'custom' | 'manual'
  binaryPath: '',
  model: '',
  customCommand: '',
  extraArgs: '',
};

export function loadLlmConfig() {
  if (!existsSync(CONFIG_PATH)) {
    return {
      baseUrl: process.env.OPENAI_BASE_URL || 'https://api.openai.com/v1',
      apiKey: process.env.OPENAI_API_KEY || '',
      model: process.env.OPENAI_MODEL || 'gpt-4o',
      temperature: 0.2,
      agent: { ...DEFAULT_AGENT_CONFIG },
    };
  }
  try {
    const parsed = JSON.parse(readFileSync(CONFIG_PATH, 'utf8'));
    return {
      baseUrl: parsed.baseUrl || 'https://api.openai.com/v1',
      apiKey: parsed.apiKey || '',
      model: parsed.model || 'gpt-4o',
      temperature: typeof parsed.temperature === 'number' ? parsed.temperature : 0.2,
      agent: { ...DEFAULT_AGENT_CONFIG, ...(parsed.agent || {}) },
    };
  } catch {
    return {
      baseUrl: 'https://api.openai.com/v1',
      apiKey: '',
      model: 'gpt-4o',
      temperature: 0.2,
      agent: { ...DEFAULT_AGENT_CONFIG },
    };
  }
}

export function loadAgentConfig() {
  return loadLlmConfig().agent || { ...DEFAULT_AGENT_CONFIG };
}

export function saveLlmConfig(cfg) {
  mkdirSync(SESSIONS_DIR, { recursive: true });
  const prev = loadLlmConfig();
  const merged = {
    ...prev,
    ...cfg,
    agent: { ...DEFAULT_AGENT_CONFIG, ...(prev.agent || {}), ...(cfg.agent || {}) },
  };
  writeFileSync(CONFIG_PATH, JSON.stringify(merged, null, 2), 'utf8');
  return merged;
}
