import React, { useState, useEffect, useRef } from 'react';
import {
  AlertCircle,
  AlertTriangle,
  Bot,
  Bug,
  Check,
  CheckCircle2,
  Code2,
  Copy,
  HelpCircle,
  Loader2,
  MessageSquareText,
  Play,
  Send,
  ShieldCheck,
  XCircle,
} from 'lucide-react';
import { WaveformTrace } from './WaveformTrace.jsx';
import { LeanCodePanel } from './LeanCodePanel.jsx';
import { PIXEL_ICONS, PixelSprite, PixelStepProgress } from './PixelArt.jsx';
import { ScopePixelFX } from './PixelStageOverlays.jsx';
import { findHighlightedLeanLines } from '../utils/clauseLeanMatcher.js';

const FALLBACK_LEAN_CHUNKS = [
  {
    label: '片段 1 · 模块配置与候选解释 (Cfg / c_*)',
    lines: [
      'import LeanSpecCore',
      'open LeanSpec',
      'inductive Klatency | c3 | c2 deriving DecidableEq',
      'structure Cfg where',
      '  c_latency  : Klatency    := .c3',
      '  h_postHold : Option Bool := none',
    ],
  },
  {
    label: '片段 2 · 端口投影与有限输入/输出域 (Ctx / Obs)',
    lines: [
      'structure Ctx where',
      '  reset : Bool',
      '  cycle : Nat',
      'structure Obs where',
      '  done   : Bool',
      '  cptext : Nat',
      'def legal (c : Ctx) : Bool := c.cycle ≤ 4',
    ],
  },
  {
    label: '片段 3 · 关系语义 admits : Cfg → Ctx → Obs → Bool',
    lines: [
      'def admits (cfg : Cfg) (c : Ctx) (o : Obs) : Bool :=',
      '  if c.reset then !o.done && o.cptext == 0',
      '  else match cfg.c_latency, cfg.h_postHold with',
      '  | .c3, none => (c.cycle == 3 && o.done) || (c.cycle == 4 && !o.done)',
      '  | .c2, _    => (c.cycle == 2 && o.done) || (c.cycle > 2 && !o.done)',
    ],
  },
];

function extractLeanChunks(leanCode) {
  if (!leanCode || leanCode.trim().length < 20) return FALLBACK_LEAN_CHUNKS;
  const lines = leanCode
    .split(/\r?\n/)
    .filter((l) => l.trim().length > 0 && !l.trim().startsWith('-- ==='));
  if (lines.length < 9) return FALLBACK_LEAN_CHUNKS;

  // Group into 3 meaningful blocks matching §1 Overview/Cfg, §2 Interface/Ctx-Obs, §3 Behavior/admits
  const ctxIdx = lines.findIndex((l) => /^structure\s+Ctx\b/.test(l.trim()));
  const admIdx = lines.findIndex((l) => /^def\s+admits\b/.test(l.trim()));

  if (ctxIdx > 2 && admIdx > ctxIdx + 2) {
    return [
      { label: '片段 1/3 · 候选解释与配置 (Cfg / c_* / h_*)', lines: lines.slice(0, Math.min(ctxIdx, 14)) },
      { label: '片段 2/3 · 端口投影与有限域 (Ctx / Obs / legal)', lines: lines.slice(ctxIdx, Math.min(admIdx, ctxIdx + 14)) },
      { label: '片段 3/3 · 关系转移语义 (admits : Cfg → Ctx → Obs → Bool)', lines: lines.slice(admIdx, admIdx + 16) },
    ];
  }

  const size = Math.ceil(lines.length / 3);
  return [
    { label: '片段 1/3 · 配置与类型定义', lines: lines.slice(0, Math.min(size, 12)) },
    { label: '片段 2/3 · 端口与状态域', lines: lines.slice(size, Math.min(size * 2, size + 12)) },
    { label: '片段 3/3 · 关系语义与属性', lines: lines.slice(size * 2, size * 2 + 14) },
  ];
}

function ProgressiveLeanStream({ leanCode, translationStep }) {
  const chunks = React.useMemo(() => extractLeanChunks(leanCode), [leanCode]);
  const activeIdx = translationStep % chunks.length;
  const activeChunk = chunks[activeIdx];
  const [visibleLines, setVisibleLines] = useState(1);

  useEffect(() => {
    setVisibleLines(1);
    const total = activeChunk.lines.length;
    const timer = setInterval(() => {
      setVisibleLines((n) => (n < total ? n + 1 : n));
    }, 140);
    return () => clearInterval(timer);
  }, [activeIdx, activeChunk]);

  return (
    <div className="border-b border-[#1d4d63] bg-[#090d12]">
      <div className="px-6 py-2.5 bg-[#0d1620] border-b border-[#1b2b3d] flex items-center justify-between gap-3 flex-wrap">
        <div className="flex items-center gap-2 min-w-0">
          <PixelSprite rows={PIXEL_ICONS.scroll} scale={1.6} />
          <span className="font-mono text-[12px] font-semibold text-[#7dd3fc] truncate">
            Lean 4 同步转译中 · {activeChunk.label}
          </span>
        </div>
        <div className="flex items-center gap-2 shrink-0">
          <span className="font-mono text-[11px] text-[#93a0b2] num">
            {visibleLines}/{activeChunk.lines.length} lines
          </span>
          <PixelStepProgress active color="#38bdf8" />
        </div>
      </div>

      <div className="px-6 py-3.5 font-mono text-[12px] leading-6 overflow-x-auto max-h-[250px] scope-scroll">
        {/* Completed previous chunks dimmed softly to show progressive accumulation */}
        {chunks.slice(0, activeIdx).map((prev, pIdx) => (
          <div key={`done-${pIdx}`} className="opacity-45 mb-2 border-l-2 border-[#1f5c43] pl-3">
            {prev.lines.slice(0, 3).map((l, i) => (
              <div key={i} className="text-[#93a0b2] whitespace-pre">
                {l}
              </div>
            ))}
            {prev.lines.length > 3 && (
              <div className="text-[11px] text-[#6ee7b7]">
                -- ✓ 已转译完成（共 {prev.lines.length} 行）
              </div>
            )}
          </div>
        ))}

        {/* Currently emerging Lean 4 lines synced to highlighted Spec section! */}
        <div className="border-l-2 border-[#38bdf8] pl-3 space-y-0.5">
          {activeChunk.lines.slice(0, visibleLines).map((line, i) => {
            const isNewest = i === visibleLines - 1;
            return (
              <div
                key={`${activeIdx}-${i}`}
                className={`whitespace-pre transition-opacity duration-150 ${
                  isNewest ? 'text-[#ffffff] bg-[#132638]/75 px-1.5 -mx-1.5 rounded-[2px]' : 'text-[#cfe3f5]'
                }`}
              >
                {line}
                {isNewest && (
                  <span className="inline-block w-2 h-3.5 bg-[#38bdf8] ml-1 align-middle animate-pulse" />
                )}
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}

const ISSUE_META = {
  ambiguity: {
    label: '存在歧义',
    pill: 'bg-[#2b200d] text-[#fde68a] border-[#614717]',
    bar: 'bg-[#fbbf24]',
    icon: AlertTriangle,
    formula: '多种理解下输出不同 · Exec(S1, u) ≠ Exec(S2, u)',
  },
  incompleteness: {
    label: '定义遗漏',
    pill: 'bg-[#0e2636] text-[#7dd3fc] border-[#1d4d63]',
    bar: 'bg-[#38bdf8]',
    icon: HelpCircle,
    formula: '未限定唯一行为 · |Exec(S1, u)| > 1',
  },
  contradiction: {
    label: '规则冲突',
    pill: 'bg-[#361520] text-[#fda4af] border-[#702438]',
    bar: 'bg-[#fb7185]',
    icon: XCircle,
    formula: '条款互相矛盾无解 · Exec(S1, u) = ∅',
  },
  bug: {
    label: '逻辑错误',
    pill: 'bg-[#361520] text-[#fda4af] border-[#702438]',
    bar: 'bg-[#fb7185]',
    icon: Bug,
    formula: '违反已声明约束 · Spec Fault',
  },
};

export function RightPane({
  session,
  selectedRoundIndex,
  showingProof,
  onSetShowingProof,
  activeIssueId,
  hoveredClause = null,
  activeAct,
  translationStep = 0,
  diagnoseFocusIssueId = null,
  kraftModalOpen = false,
  onOpenKraftModal,
  onSelectIssue,
  onAnswerProgressChange,
  onStartRound,
  onCancelTask,
  onSubmitAnswers,
  onRunProve,
  onOpenSettings,
  onSwitchToApiMode,
}) {
  const [subTab, setSubTab] = useState('qa');
  const [answers, setAnswers] = useState({});
  const [autoNextRound, setAutoNextRound] = useState(true);
  const [submitting, setSubmitting] = useState(false);
  const [copiedAgentHint, setCopiedAgentHint] = useState(false);
  const [elapsedSec, setElapsedSec] = useState(0);
  const listRef = useRef(null);
  const streamBoxRef = useRef(null);
  const leanLiveBoxRef = useRef(null);

  const rounds = session?.rounds || [];
  const latestRoundIdx = rounds.length - 1;
  const activeRound =
    selectedRoundIndex >= 0 && selectedRoundIndex < rounds.length
      ? rounds[selectedRoundIndex]
      : latestRoundIdx >= 0
        ? rounds[latestRoundIdx]
        : null;

  const isLatestRound = activeRound && activeRound.roundNumber === rounds.length;
  const isBusy = ['formalizing', 'diagnosing', 'revising', 'proving'].includes(session?.status);
  const isWaitingAgent = session?.status === 'waiting_agent';

  // Live ticking elapsed timer whenever backend is actively streaming LLM or compiling Lean 4
  useEffect(() => {
    if (!isBusy) {
      setElapsedSec(0);
      return;
    }
    const baseMs = session?.liveProgress?.startedAt
      ? new Date(session.liveProgress.startedAt).getTime()
      : Date.now();
    const update = () => setElapsedSec(Math.max(0, (Date.now() - baseMs) / 1000));
    update();
    const timer = setInterval(update, 100);
    return () => clearInterval(timer);
  }, [isBusy, session?.liveProgress?.startedAt]);

  // Auto-scroll live streaming code output to newest lines
  useEffect(() => {
    if (streamBoxRef.current) {
      streamBoxRef.current.scrollTop = streamBoxRef.current.scrollHeight;
    }
  }, [session?.liveProgress?.streamPreview, session?.liveProgress?.events?.length]);

  const liveLeanHighlight = React.useMemo(
    () => findHighlightedLeanLines(session?.liveProgress?.liveLeanCode || '', hoveredClause),
    [session?.liveProgress?.liveLeanCode, hoveredClause]
  );

  // Auto-scroll live Lean viewer to hovered Spec's matching block (or newest line if not hovering)
  useEffect(() => {
    if (!leanLiveBoxRef.current) return;
    if (liveLeanHighlight.firstLine) {
      const t = setTimeout(() => {
        const el = leanLiveBoxRef.current?.querySelector(
          `[data-live-lean-line="${liveLeanHighlight.firstLine}"]`
        );
        if (el) el.scrollIntoView({ behavior: 'smooth', block: 'center' });
      }, 90);
      return () => clearTimeout(t);
    }
    leanLiveBoxRef.current.scrollTop = leanLiveBoxRef.current.scrollHeight;
  }, [session?.liveProgress?.liveLeanCode, liveLeanHighlight.firstLine]);

  useEffect(() => {
    if (showingProof) {
      setSubTab('proof');
    } else if (subTab === 'proof') {
      setSubTab('qa');
    }
  }, [showingProof]);

  useEffect(() => {
    if (!activeRound) {
      setAnswers({});
      return;
    }
    const init = {};
    for (const q of activeRound.questions || []) {
      init[q.id] = q.answer || '';
    }
    setAnswers(init);
  }, [session?.id, activeRound?.roundNumber, activeRound?.questions?.length]);

  useEffect(() => {
    if (!activeIssueId || !listRef.current || subTab !== 'qa') return;
    const el = listRef.current.querySelector(`[data-issue-card="${activeIssueId}"]`);
    if (el) {
      el.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }, [activeIssueId, subTab]);

  const counts = (activeRound?.issues || []).reduce(
    (acc, i) => {
      acc[i.type] = (acc[i.type] || 0) + 1;
      return acc;
    },
    { ambiguity: 0, incompleteness: 0, contradiction: 0, bug: 0 }
  );

  const unansweredCount = (activeRound?.questions || []).filter(
    (q) => !(answers[q.id] || '').trim()
  ).length;

  useEffect(() => {
    const total = (activeRound?.questions || []).length;
    const answered = total - unansweredCount;
    onAnswerProgressChange?.({ answered, total });
  }, [unansweredCount, activeRound?.questions?.length, onAnswerProgressChange]);

  async function handleSubmit(e) {
    e?.preventDefault();
    if (!activeRound) return;
    setSubmitting(true);
    try {
      await onSubmitAnswers(answers, autoNextRound);
    } finally {
      setSubmitting(false);
    }
  }

  function copyAgentPrompt() {
    const prompt = `请查看 sessions/${session.id}/PENDING_AGENT_TASK.md 并按照 LeanHardware Stage 1 流程运行真实 Lean 4，将结果推送到 http://127.0.0.1:3847/api/sessions/${session.id}/agent-push`;
    navigator.clipboard.writeText(prompt);
    setCopiedAgentHint(true);
    setTimeout(() => setCopiedAgentHint(false), 1800);
  }

  return (
    <section
      aria-label="右侧 Lean 4 形式化与示波器面板"
      className="flex flex-col h-full bg-[var(--scope-bg)] text-[var(--scope-text)] min-w-0 relative"
    >
      <ScopePixelFX activeAct={kraftModalOpen && activeAct === 'waiting_answers' ? null : activeAct} />
      {/* Obsidian Instrument Tab Bar */}
      <div className="px-5 pt-2.5 border-b border-[var(--scope-border)] bg-[var(--scope-bg)] flex items-end justify-between gap-2 shrink-0">
        <div className="flex items-center gap-4 sm:gap-5 overflow-x-auto overflow-y-hidden min-w-0">
          <button
            type="button"
            onClick={() => {
              onSetShowingProof(false);
              setSubTab('qa');
            }}
            className={`pb-2.5 text-[13px] font-medium border-b-2 -mb-px flex items-center gap-1.5 transition-colors cursor-pointer shrink-0 ${
              subTab === 'qa'
                ? 'border-[#38bdf8] text-[#ffffff] font-semibold'
                : 'border-transparent text-[#8b97a8] hover:text-[#edf1f7]'
            }`}
          >
            <MessageSquareText className="w-3.5 h-3.5" />
            <span>问题与问答</span>
            {activeRound && (activeRound.issues?.length || 0) > 0 && (
              <span className="px-1.5 py-0.2 rounded-[3px] text-[11px] font-mono bg-[#1c2532] text-[#7dd3fc] num">
                {activeRound.issues.length}
              </span>
            )}
          </button>

          <button
            type="button"
            onClick={() => {
              onSetShowingProof(false);
              setSubTab('lean');
            }}
            className={`pb-2.5 text-[13px] font-medium border-b-2 -mb-px flex items-center gap-1.5 transition-colors cursor-pointer shrink-0 ${
              subTab === 'lean'
                ? 'border-[#38bdf8] text-[#ffffff] font-semibold'
                : 'border-transparent text-[#8b97a8] hover:text-[#edf1f7]'
            }`}
          >
            <Code2 className="w-3.5 h-3.5" />
            <span>底层模型 (Lean 4)</span>
            {activeRound && (activeRound.candidates?.length || 0) > 0 && (
              <span className="px-1.5 py-0.2 rounded-[3px] text-[11px] font-mono bg-[#1c2532] text-[#6ee7b7] num">
                {activeRound.candidates.length}
              </span>
            )}
          </button>

          <button
            type="button"
            onClick={() => {
              onSetShowingProof(true);
              setSubTab('proof');
            }}
            className={`pb-2.5 text-[13px] font-medium border-b-2 -mb-px flex items-center gap-1.5 transition-colors cursor-pointer shrink-0 ${
              subTab === 'proof'
                ? 'border-[#34d399] text-[#ffffff] font-semibold'
                : 'border-transparent text-[#8b97a8] hover:text-[#edf1f7]'
            }`}
          >
            <ShieldCheck className="w-3.5 h-3.5" />
            <span>定稿校验</span>
          </button>
        </div>

        <div className="pb-2 shrink-0 flex items-center gap-2">
          {session && isBusy && (
            <button
              type="button"
              onClick={() => onCancelTask?.()}
              className="h-7 px-3 rounded-[5px] border border-[#f43f5e]/70 bg-[#4c1322] hover:bg-[#6b192f] text-[12px] font-semibold text-[#ffe4e6] flex items-center gap-1.5 cursor-pointer shadow-sm transition-colors"
              title="立即停止当前正在运行的 Agent / 检查任务（进度会自动保留，可断点续跑）"
            >
              <span className="w-2 h-2 rounded-[1px] bg-[#fb7185] shrink-0" />
              <span>停止任务</span>
            </button>
          )}
          {session && !isBusy && (
            <button
              type="button"
              onClick={onStartRound}
              className="h-7 px-2.5 rounded-[5px] border border-[#2a3647] bg-[#141a22] hover:bg-[#1c2532] text-[12px] font-medium text-[#edf1f7] hidden sm:flex items-center gap-1.5 cursor-pointer"
            >
              <Play className="w-3 h-3 text-[#38bdf8]" />
              <span>{rounds.length === 0 ? '开始检查规格' : '再检查一轮'}</span>
            </button>
          )}
        </div>
      </div>

      {/* Compact Live Working Strip ONLY when viewing Lean/Proof tab (QA tab already shows the full Live Monitor) */}
      {isBusy && subTab !== 'qa' && (
        <div className="px-5 py-2 bg-[#0e2230] border-b border-[#1d4d63] flex items-center justify-between gap-3 text-[12.5px] text-[#bae6fd] shrink-0">
          <div className="flex items-center gap-2.5 min-w-0">
            <PixelSprite
              rows={
                session?.status === 'diagnosing'
                  ? PIXEL_ICONS.magnifier
                  : session?.status === 'revising'
                    ? PIXEL_ICONS.quill
                    : session?.status === 'proving'
                      ? PIXEL_ICONS.seal
                      : PIXEL_ICONS.scroll
              }
              scale={2}
            />
            {session?.liveProgress?.stepLabel && (
              <span className="px-1.5 py-0.5 rounded-[3px] bg-[#133247] border border-[#38bdf8]/40 text-[11px] font-semibold text-[#7dd3fc] shrink-0">
                {session.liveProgress.stepLabel}
              </span>
            )}
            <span className="truncate">{session?.liveProgress?.detail || session.statusMessage}</span>
          </div>
          <PixelStepProgress active color="#38bdf8" />
        </div>
      )}

      {/* Agent Collaboration Strip */}
      {isWaitingAgent && (
        <div className="px-5 py-2.5 bg-[#0f291e] border-b border-[#1f5c43] flex items-center justify-between gap-3 text-[12px] text-[#a7f3d0] shrink-0 flex-wrap">
          <div className="flex items-center gap-2 min-w-0">
            <Bot className="w-4 h-4 text-[#34d399] shrink-0" />
            <span className="truncate">
              等待 Agent 处理 <code className="font-mono text-white">sessions/{session.id}/PENDING_AGENT_TASK.md</code>
            </span>
          </div>
          <button
            type="button"
            onClick={copyAgentPrompt}
            className="h-7 px-2.5 rounded-[5px] bg-[#34d399] text-[#052e1c] font-semibold flex items-center gap-1 cursor-pointer shrink-0"
          >
            {copiedAgentHint ? <Check className="w-3.5 h-3.5" /> : <Copy className="w-3.5 h-3.5" />}
            <span>{copiedAgentHint ? '已复制' : '复制指令'}</span>
          </button>
        </div>
      )}

      {/* Error Strip */}
      {session?.status === 'error' && (
        <div className="px-5 py-2.5 bg-[#361520] border-b border-[#702438] space-y-2 text-[12.5px] text-[#fda4af] shrink-0">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2 min-w-0">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span className="break-words">{session.statusMessage}</span>
            </div>
            <button
              type="button"
              onClick={() => onOpenSettings?.()}
              className="h-6 px-2 rounded-[4px] border border-[#881337] bg-[#4c0519] hover:bg-[#6b0c25] text-[11.5px] text-[#ffe4e6] shrink-0 cursor-pointer"
            >
              检查 Agent / API 配置
            </button>
          </div>
          {session?.liveProgress?.streamPreview && (
            <pre className="p-2.5 rounded-[4px] bg-[#1d0b11] border border-[#591829] font-mono text-[11px] text-[#fecdd3] whitespace-pre-wrap max-h-32 overflow-y-auto scope-scroll">
              {session.liveProgress.streamPreview.slice(-1200)}
            </pre>
          )}
        </div>
      )}

      {/* TAB 1: DIAGNOSIS & INTERACTIVE Q&A (Clean full-bleed instrument rows — ZERO card-in-card!) */}
      {subTab === 'qa' && (
        <div className="flex-1 flex flex-col min-h-0">
          {/* Act 1 Synchronized Progressive Lean 4 Emergence ONLY when previewing an existing round (not live streaming) */}
          {!isBusy && !isWaitingAgent && activeAct === 'formalizing' && activeRound && (
            <ProgressiveLeanStream
              leanCode={
                activeRound?.candidates?.find((c) => c.id === 'Partial.lean')?.leanCode ||
                activeRound?.candidates?.[0]?.leanCode ||
                ''
              }
              translationStep={translationStep}
            />
          )}

          {/* REAL-TIME LIVE STREAMING MONITOR (visible immediately even during Round 1 when activeRound is null!) */}
          {isBusy ? (
            <div className="flex-1 overflow-y-auto scope-scroll p-6 space-y-5">
              {/* Live Header + Ticking Clock + Streamed Chars */}
              <div className="p-4 rounded-[8px] bg-[#0e1620] border border-[#1f3b52] space-y-3">
                <div className="flex items-center justify-between gap-3 flex-wrap">
                  <div className="flex items-center gap-2.5 min-w-0">
                    <Loader2 className="w-4 h-4 text-[#38bdf8] animate-spin shrink-0" />
                    <span className="text-[14px] font-semibold text-[#f3f6fa] truncate">
                      {session?.liveProgress?.stepLabel || '正在执行 Stage 1'}
                    </span>
                  </div>
                  <div className="flex items-center gap-2 font-mono text-[12px] num shrink-0">
                    {session?.liveProgress?.agentName && (
                      <span className="px-2 py-0.5 rounded-[4px] bg-[#0f291e] text-[#6ee7b7] border border-[#1f5c43]">
                        {session.liveProgress.agentName}
                      </span>
                    )}
                    {session?.liveProgress?.streamedChars > 0 && (
                      <span className="px-2 py-0.5 rounded-[4px] bg-[#132638] text-[#7dd3fc] border border-[#1f4460]">
                        已生成 {session.liveProgress.streamedChars.toLocaleString()} chars
                      </span>
                    )}
                    <span className="px-2 py-0.5 rounded-[4px] bg-[#141c26] text-[#6ee7b7] border border-[#243243]">
                      已耗时 {elapsedSec.toFixed(1)}s
                    </span>
                    <button
                      type="button"
                      onClick={() => onCancelTask?.()}
                      className="h-7 px-3 rounded-[4px] border border-[#f43f5e]/80 bg-[#5e1529] hover:bg-[#7c1b36] text-[#ffe4e6] text-[12px] font-sans font-semibold flex items-center gap-1.5 cursor-pointer transition-colors"
                      title="立即停止当前任务（已有文件与会话 ID 会自动保留）"
                    >
                      <span className="w-2 h-2 rounded-[1px] bg-[#fda4af]" />
                      <span>停止任务</span>
                    </button>
                  </div>
                </div>

                <p className="text-[13px] text-[#bae6fd] leading-relaxed">
                  {session?.liveProgress?.detail || session?.statusMessage}
                </p>

                {/* 3-Step Live Stage Indicator */}
                <div className="grid grid-cols-3 gap-2 pt-1 text-[12px] font-sans">
                  {[
                    { key: 'formalizing', label: '1. 条款拆解与建模' },
                    { key: 'diagnosing', label: '2. Lean 4 搜索与认证' },
                    { key: 'revising', label: '3. 合成问题 / 修订' },
                  ].map((st, idx) => {
                    const currentIdx =
                      session?.status === 'formalizing'
                        ? 0
                        : session?.status === 'diagnosing'
                          ? (session?.liveProgress?.stepLabel || '').includes('3/3')
                            ? 2
                            : 1
                          : 2;
                    const isDone = idx < currentIdx;
                    const isCurr = idx === currentIdx;
                    return (
                      <div
                        key={st.key}
                        className={`px-2.5 py-1.5 rounded-[5px] border flex items-center gap-1.5 ${
                          isCurr
                            ? 'bg-[#122a3d] border-[#38bdf8]/70 text-[#e0f2fe] font-semibold'
                            : isDone
                              ? 'bg-[#0f291e] border-[#1f5c43] text-[#6ee7b7]'
                              : 'bg-[#0b0f14] border-[#1e2734] text-[#64748b]'
                        }`}
                      >
                        <span
                          className={`w-1.5 h-1.5 rounded-full shrink-0 ${
                            isCurr
                              ? 'bg-[#38bdf8] animate-pulse'
                              : isDone
                                ? 'bg-[#34d399]'
                                : 'bg-[#334155]'
                          }`}
                        />
                        <span className="truncate">{st.label}</span>
                      </div>
                    );
                  })}
                </div>
              </div>

              {/* PRIMARY PANEL: Real-Time Lean 4 Source Code Viewer (live disk watch + LLM stream!) */}
              <div className="rounded-[8px] border border-[#1f4460] bg-[#080c11] overflow-hidden">
                <div className="px-4 py-2 bg-[#0f1824] border-b border-[#1c2d40] flex items-center justify-between gap-2 flex-wrap">
                  <div className="flex items-center gap-2 min-w-0">
                    <span className="w-2 h-2 rounded-full bg-[#34d399] animate-pulse shrink-0" />
                    <Code2 className="w-3.5 h-3.5 text-[#38bdf8] shrink-0" />
                    <span className="text-[12.5px] font-semibold text-[#eef2f6] truncate">
                      实时 Lean 4 代码 · {session?.liveProgress?.liveLeanFile || 'Partial.lean'}
                    </span>
                    {session?.liveProgress?.liveLeanLineCount > 0 && (
                      <span className="px-1.5 py-0.2 rounded-[3px] bg-[#142638] text-[#7dd3fc] font-mono text-[11px] num">
                        {session.liveProgress.liveLeanLineCount} 行
                      </span>
                    )}
                  </div>
                  {(session?.liveProgress?.liveLeanSymbols || []).length > 0 && (
                    <div className="flex items-center gap-1 flex-wrap">
                      {session.liveProgress.liveLeanSymbols.slice(0, 5).map((sym) => (
                        <span
                          key={sym}
                          className="px-1.5 py-0.2 rounded-[3px] bg-[#13202d] border border-[#223447] font-mono text-[10.5px] text-[#93c5fd]"
                        >
                          {sym}
                        </span>
                      ))}
                    </div>
                  )}
                </div>
                {hoveredClause && session?.liveProgress?.liveLeanCode && (
                  <div className="px-4 py-1.5 bg-[#0d2233] border-b border-[#1d4d6b] flex items-center justify-between gap-2 text-[11.5px]">
                    <span className="text-[#e0f2fe] truncate">
                      对应左侧：<strong className="font-mono text-[#7dd3fc]">{hoveredClause.id}</strong> · {hoveredClause.excerpt}
                    </span>
                    <span className="shrink-0 font-mono text-[11px]">
                      {liveLeanHighlight.lineSet.size > 0 ? (
                        <span className="px-1.5 py-0.5 rounded-[3px] bg-[#0f2e22] text-[#6ee7b7] border border-[#1f5c43] num">
                          高亮 {liveLeanHighlight.lineSet.size} 行 (L{liveLeanHighlight.firstLine})
                        </span>
                      ) : (
                        <span className="text-[#8b97a8]">当前代码暂未命中</span>
                      )}
                    </span>
                  </div>
                )}
                {session?.liveProgress?.liveLeanCode ? (
                  <div
                    ref={leanLiveBoxRef}
                    className="p-3.5 font-mono text-[12px] leading-6 text-[#dce8f5] max-h-[340px] overflow-auto scope-scroll"
                  >
                    {session.liveProgress.liveLeanCode.split(/\r?\n/).map((line, i, arr) => {
                      const lineNum = i + 1;
                      const isHit = liveLeanHighlight.lineSet.has(lineNum);
                      const isDimmed = hoveredClause && liveLeanHighlight.lineSet.size > 0 && !isHit;
                      const isRecent = !hoveredClause && i >= Math.max(0, arr.length - 4);
                      return (
                        <div
                          key={i}
                          data-live-lean-line={lineNum}
                          className={`flex gap-3 px-1.5 rounded-[3px] transition-all duration-150 ${
                            isHit
                              ? 'bg-[#0c4a6e]/95 border-l-4 border-[#38bdf8] ring-1 ring-inset ring-[#38bdf8]/45 text-[#ffffff] shadow-[inset_0_0_24px_rgba(56,189,248,0.28)]'
                              : isDimmed
                                ? 'opacity-35 border-l-4 border-transparent'
                                : isRecent
                                  ? 'bg-[#122638]/70 text-[#ffffff] border-l-4 border-transparent'
                                  : 'border-l-4 border-transparent'
                          }`}
                        >
                          <span
                            className={`w-7 text-right select-none shrink-0 num ${
                              isHit ? 'text-[#7dd3fc] font-semibold' : 'text-[#4f6075]'
                            }`}
                          >
                            {lineNum}
                          </span>
                          <span className="whitespace-pre">{line || ' '}</span>
                        </div>
                      );
                    })}
                  </div>
                ) : (
                  <div className="px-4 py-6 text-center space-y-1.5">
                    <div className="text-[12.5px] text-[#9fb2c7]">
                      Agent 正在拆解 Spec 条款，一旦写入 <code className="text-[#7dd3fc]">Partial.lean</code>（或编译修复改动）将在此实时展示完整 Lean 4 源码…
                    </div>
                  </div>
                )}
              </div>

              {/* SECONDARY PANEL: Compact Agent Activity & Tool Call Log */}
              <div className="rounded-[8px] border border-[#1e2734] bg-[#0a0e14] overflow-hidden">
                <div className="px-4 py-1.5 bg-[#111720] border-b border-[#1d2633] flex items-center justify-between text-[11.5px] text-[#8b97a8]">
                  <span className="flex items-center gap-2 font-medium">
                    <span className="w-1.5 h-1.5 rounded-full bg-[#38bdf8] animate-pulse" />
                    <span>Agent 工具与终端动态</span>
                  </span>
                  <span className="font-mono text-[11px] text-[#64748b]">LIVE</span>
                </div>
                <pre
                  ref={streamBoxRef}
                  className="p-3.5 font-mono text-[11.5px] leading-5 text-[#9fb2c7] whitespace-pre-wrap break-words max-h-[160px] overflow-y-auto scope-scroll"
                >
                  {session?.liveProgress?.streamPreview ||
                    '正在建立连接，等待 Agent 首个输出…'}
                  <span className="inline-block w-1.5 h-3 bg-[#38bdf8] ml-1 align-middle animate-pulse" />
                </pre>
              </div>

              {/* Real-Time Milestone Timeline */}
              {(session?.liveProgress?.events || []).length > 0 && (
                <div className="rounded-[8px] border border-[#1e2734] bg-[#0c1016] p-4 space-y-2">
                  <div className="text-[12px] font-sans font-semibold text-[#93a0b2]">
                    实时执行日志
                  </div>
                  <div className="space-y-1.5 text-[12.5px] font-sans">
                    {session.liveProgress.events.slice(-8).map((ev, i) => (
                      <div key={i} className="flex items-start gap-2 leading-relaxed">
                        <span
                          className={`shrink-0 ${
                            ev.level === 'success'
                              ? 'text-[#6ee7b7]'
                              : ev.level === 'warn'
                                ? 'text-[#fde68a]'
                                : ev.level === 'error'
                                  ? 'text-[#fda4af]'
                                  : 'text-[#38bdf8]'
                          }`}
                        >
                          [{ev.stepLabel}]
                        </span>
                        <span className="text-[#cbd5e1]">{ev.detail}</span>
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </div>
          ) : isWaitingAgent && !activeRound ? (
            /* CLEAR AGENT WAITING PANEL (Never show misleading "Start Round 1" button!) */
            <div className="flex-1 flex flex-col items-center justify-center p-8 text-center">
              <div className="max-w-lg w-full p-6 rounded-[10px] bg-[#111822] border border-[#1f5c43]/80 space-y-4 text-left">
                <div className="flex items-center gap-3">
                  <div className="w-10 h-10 rounded-[8px] bg-[#0f291e] border border-[#1f5c43] flex items-center justify-center shrink-0">
                    <Bot className="w-5 h-5 text-[#34d399]" />
                  </div>
                  <div>
                    <div className="flex items-center gap-2">
                      <h2 className="text-[15.5px] font-semibold text-[#f3f6fa]">
                        当前处于 Agent 协作待命状态
                      </h2>
                      <span className="px-1.5 py-0.5 rounded-[3px] bg-[#2b200d] border border-[#614717] text-[#fde68a] font-mono text-[11px]">
                        已暂停 · 非卡死
                      </span>
                    </div>
                    <p className="text-[12.5px] text-[#93a0b2] mt-0.5">
                      Agent 模式不会自动调用外部大模型，正等待你把任务交给我（或外部 Agent），或者直接切换为 LLM API 自动运行。
                    </p>
                  </div>
                </div>

                <div className="p-3 rounded-[6px] bg-[#0a0e14] border border-[#1f2a38] font-mono text-[12px] text-[#cbd5e1] space-y-1">
                  <div className="text-[#8b97a8]">已生成任务文件：</div>
                  <div className="text-[#6ee7b7] break-all">
                    sessions/{session.id}/PENDING_AGENT_TASK.md
                  </div>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5 pt-1">
                  <button
                    type="button"
                    onClick={() => onStartRound?.()}
                    className="h-9 px-3.5 rounded-[6px] bg-[#34d399] hover:bg-[#4ade80] text-[#052e1c] text-[13px] font-semibold flex items-center justify-center gap-1.5 cursor-pointer"
                  >
                    <Play className="w-4 h-4" />
                    <span>立即透传给本地 Agent CLI</span>
                  </button>
                  <button
                    type="button"
                    onClick={() => onOpenSettings?.()}
                    className="h-9 px-3.5 rounded-[6px] border border-[#2d3b4e] bg-[#16202c] hover:bg-[#1f2c3d] text-[#edf1f7] text-[13px] font-medium flex items-center justify-center gap-1.5 cursor-pointer"
                  >
                    <Bot className="w-3.5 h-3.5 text-[#38bdf8]" />
                    <span>切换 Agent CLI / LLM API</span>
                  </button>
                </div>
              </div>
            </div>
          ) : !activeRound ? (
            <div className="flex-1 flex flex-col items-center justify-center p-10 text-center">
              <div className="w-11 h-11 rounded-[8px] bg-[#141a22] border border-[#253140] flex items-center justify-center mb-3">
                <Code2 className="w-5 h-5 text-[#38bdf8]" />
              </div>
              <h2 className="text-[16px] font-semibold text-[#edf1f7]">
                准备检查这份硬件规格书
              </h2>
              <p className="text-[13px] text-[#93a0b2] max-w-md mt-1.5 leading-relaxed">
                系统会自动解析左侧文档，通过底层形式化引擎找出有歧义、遗漏或互相冲突的条款，并生成直观波形和确认问题。
              </p>
              <button
                type="button"
                onClick={onStartRound}
                disabled={isBusy}
                className="mt-5 h-9 px-4 rounded-[6px] bg-[#faf8f3] hover:bg-white text-[#141413] text-[13px] font-semibold flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
              >
                <Play className="w-3.5 h-3.5" />
                <span>
                  {session?.liveProgress?.liveLeanCode || Object.keys(session?.agentCheckpoints || {}).length > 0
                    ? '继续上次检查（断点续跑）'
                    : '开始检查规格问题'}
                </span>
              </button>
            </div>
          ) : (
            <>
              <div ref={listRef} className="flex-1 overflow-y-auto scope-scroll divide-y divide-[#1c2430]">
                {/* Round Telemetry Header Band */}
                <div className="px-6 py-4 bg-[#11161e]">
                  <div className="flex items-center justify-between gap-3 flex-wrap">
                    <div className="flex items-center gap-2.5">
                      <span className="font-mono text-[12px] font-semibold px-2 py-0.5 rounded-[4px] bg-[#1d2735] text-[#d4a03a] border border-[#344254] num">
                        第 {activeRound.roundNumber} 轮
                      </span>
                      <h2 className="text-[15px] font-semibold text-[#f3f6fa]">
                        本轮规格检查结果
                      </h2>
                    </div>
                    <div className="flex items-center gap-2 text-[12px] font-mono num">
                      {counts.ambiguity > 0 && (
                        <span className="text-[#fde68a]">歧义 {counts.ambiguity}</span>
                      )}
                      {counts.incompleteness > 0 && (
                        <span className="text-[#7dd3fc]">缺失 {counts.incompleteness}</span>
                      )}
                      {counts.contradiction > 0 && (
                        <span className="text-[#fda4af]">矛盾 {counts.contradiction}</span>
                      )}
                      {counts.bug > 0 && <span className="text-[#fda4af]">Bug {counts.bug}</span>}
                      {activeRound.issues?.length === 0 && (
                        <span className="text-[#6ee7b7]">0 项疑点</span>
                      )}
                    </div>
                  </div>
                  {activeRound.summary && (
                    <p className="text-[13px] text-[#9aa7b8] mt-2 leading-relaxed">
                      {activeRound.summary}
                    </p>
                  )}

                  {/* Official LeanSpecCore Relational Kernel Telemetry Strip */}
                  {activeRound.relationalKernel && (
                    <div className="mt-3 pt-3 border-t border-[#1d2634] flex flex-wrap items-center gap-x-4 gap-y-1.5 text-[11.5px] font-mono num">
                      {activeRound.relationalKernel.domain && (
                        <span className="text-[#93a0b2]">
                          域覆盖{' '}
                          <strong className="text-[#e2e8f0]">
                            {activeRound.relationalKernel.domain.ctx_legal}/{activeRound.relationalKernel.domain.ctx_total} ctx × {activeRound.relationalKernel.domain.obs_total} obs
                          </strong>
                          {activeRound.relationalKernel.domain.cost_sorted ? ' · cost_sorted' : ''}
                        </span>
                      )}
                      {activeRound.relationalKernel.summary && (
                        <span className="text-[#6ee7b7] inline-flex items-center gap-1">
                          <CheckCircle2 className="w-3.5 h-3.5" />
                          <span>
                            {activeRound.relationalKernel.summary.totalTheorems} 条见证定理 ·{' '}
                            {activeRound.relationalKernel.summary.sorryAxCount} sorryAx
                          </span>
                        </span>
                      )}
                      {(activeRound.relationalKernel.redundantPairs || []).map((rp, rIdx) => (
                        <span
                          key={`red-${rIdx}`}
                          className="px-2 py-0.5 rounded-[3px] bg-[#172130] text-[#7dd3fc]"
                          title="LeanSpec.queryEquivalence 证明这两个解释在合法域上完全等价，自动合并"
                        >
                          冗余合并: {rp.choice} ({rp.a} ≡ {rp.b})
                        </span>
                      ))}
                      {(activeRound.relationalKernel.propertyChecks || [])
                        .filter((p) => p.vacuous)
                        .map((vp, vIdx) => (
                          <span
                            key={`vac-${vIdx}`}
                            className="px-2 py-0.5 rounded-[3px] bg-[#2b200d] text-[#fde68a]"
                            title="LeanSpec.vacuous 检测到该属性前件在合法域从未触发，属于无意义虚真属性"
                          >
                            虚真预警: {vp.name} (vacuous)
                          </span>
                        ))}
                      {(activeRound.relationalKernel.pinnedProps || []).map((pp, pIdx) => (
                        <span
                          key={`pin-${pIdx}`}
                          className="px-2 py-0.5 rounded-[3px] bg-[#0f2e22] text-[#6ee7b7]"
                          title="LeanSpec.emitPropertyPin 用已有属性直接锁定唯一合法解释"
                        >
                          属性剪枝: {pp.name} (pinning)
                        </span>
                      ))}
                      {activeRound.relationalKernel.bvDiagnose?.enabled && (
                        <span
                          className="px-2 py-0.5 rounded-[3px] bg-[#162238] border border-[#38bdf8]/40 text-[#93c5fd] inline-flex items-center gap-1"
                          title="Lean 4 内置 CaDiCaL SAT 求解器 (bv_decide) 在完整 BitVec 位宽空间自动求解，不依赖手选输入激励"
                        >
                          <ShieldCheck className="w-3 h-3 text-[#38bdf8]" />
                          <span>
                            SAT 全位宽: 证毕 {activeRound.relationalKernel.bvDiagnose.summary?.proved || 0} · 反例 {activeRound.relationalKernel.bvDiagnose.summary?.counterexamples || 0}
                          </span>
                        </span>
                      )}
                      {activeRound.relationalKernel.bmcDiagnose?.enabled && (
                        <span
                          className="px-2 py-0.5 rounded-[3px] bg-[#1b1836] border border-[#818cf8]/40 text-[#c7d2fe] inline-flex items-center gap-1"
                          title="从复位态 bvInit 出发做多拍有界模型检验 (BMC) + 任意协议交错 (bvAssume) + 无限拍 1-归纳证明，杜绝不可达幽灵状态"
                        >
                          <ShieldCheck className="w-3 h-3 text-[#818cf8]" />
                          <span>
                            多拍 BMC (k≤{activeRound.relationalKernel.bmcDiagnose.depth || 4}):
                            {(activeRound.relationalKernel.bmcDiagnose.summary?.inductionProved || 0) > 0
                              ? ` 无限归纳 ${activeRound.relationalKernel.bmcDiagnose.summary.inductionProved} ·`
                              : ''}{' '}
                            证毕 {activeRound.relationalKernel.bmcDiagnose.summary?.proved || 0} · 反例 {activeRound.relationalKernel.bmcDiagnose.summary?.counterexamples || 0}
                          </span>
                        </span>
                      )}
                      {activeRound.relationalKernel.symDiagnose?.enabled && (
                        <span
                          className="px-2 py-0.5 rounded-[3px] bg-[#0f2928] border border-[#2dd4bf]/40 text-[#99f6e4] inline-flex items-center gap-1"
                          title="Lean 4 内置 omega / grind 符号代数求解器，覆盖参数化位宽与无界算术性质"
                        >
                          <ShieldCheck className="w-3 h-3 text-[#2dd4bf]" />
                          <span>
                            符号代数: 证毕 {activeRound.relationalKernel.symDiagnose.summary?.proved || 0}/{activeRound.relationalKernel.symDiagnose.summary?.total || 0}
                          </span>
                        </span>
                      )}
                      {activeRound.relationalKernel.fuzzDiagnose?.enabled && (
                        <span
                          className="px-2 py-0.5 rounded-[3px] bg-[#2a1f10] border border-[#f59e0b]/40 text-[#fde68a] inline-flex items-center gap-1"
                          title="Lean 4 内置 SplitMix64 硬件边界+多拍随机激励模糊搜索（专攻 32×32 乘法、取模/除法、CRC 等非线性算术）"
                        >
                          <span>
                            边界模糊: {activeRound.relationalKernel.fuzzDiagnose.summary?.totalTrials || 0} 次 · 反例 {activeRound.relationalKernel.fuzzDiagnose.summary?.counterexamples || 0}
                          </span>
                        </span>
                      )}
                      {activeRound.pinVerification?.ok && (
                        <span
                          className={`px-2 py-0.5 rounded-[3px] inline-flex items-center gap-1 ${
                            activeRound.pinVerification.dead
                              ? 'bg-[#361520] text-[#fda4af]'
                              : activeRound.pinVerification.determined
                                ? 'bg-[#0f2e22] text-[#6ee7b7]'
                                : 'bg-[#0e2636] text-[#7dd3fc]'
                          }`}
                          title={`PinCheck.lean 回归校验：${activeRound.pinVerification.pinnedCfgExpr}`}
                        >
                          <ShieldCheck className="w-3 h-3" />
                          <span>
                            {activeRound.pinVerification.dead
                              ? '钉死回归: 发现矛盾 ∅'
                              : activeRound.pinVerification.determined
                                ? '钉死回归: determined=true · 0 矛盾'
                                : '钉死回归: 0 矛盾 (保留自由度)'}
                          </span>
                        </span>
                      )}
                    </div>
                  )}
                </div>

                {/* Diagnosed Issues (Flat Full-Width Instrument Rows) */}
                {(activeRound.issues || []).map((iss) => {
                  const meta = ISSUE_META[iss.type] || ISSUE_META.ambiguity;
                  const Icon = meta.icon;
                  const isDiagnoseHit = diagnoseFocusIssueId && diagnoseFocusIssueId === iss.id;
                  const isActive = activeIssueId === iss.id;
                  return (
                    <article
                      key={iss.id}
                      data-issue-card={iss.id}
                      onClick={() => onSelectIssue(iss.id)}
                      className={`px-6 py-5 transition-colors cursor-pointer relative ${
                        isDiagnoseHit
                          ? 'bg-[#21131b] ring-1 ring-inset ring-[#fb7185]/45'
                          : isActive
                            ? 'bg-[#151e29]'
                            : 'hover:bg-[#121821]'
                      }`}
                    >
                      {/* Crisp left edge accent bar */}
                      <div
                        className={`absolute left-0 top-0 bottom-0 w-[3px] ${
                          isDiagnoseHit ? 'bg-[#fb7185]' : isActive ? 'bg-[#38bdf8]' : meta.bar
                        }`}
                      />

                      <div className="flex items-center justify-between gap-2 flex-wrap">
                        <div className="flex items-center gap-2 flex-wrap">
                          <span
                            title={meta.formula}
                            className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-[4px] text-[12px] font-medium border ${meta.pill}`}
                          >
                            <Icon className="w-3.5 h-3.5" />
                            {meta.label}
                          </span>
                          <span className="font-mono text-[12px] font-semibold text-[#e2e8f0]">
                            {iss.id}
                          </span>
                        </div>

                        <div className="flex items-center gap-1.5 shrink-0">
                          {iss.bmcTrace && iss.bmcTrace.length > 0 && (
                            <span
                              title="由多拍有界模型检验 (BMC) 从复位态出发自动搜出的可达反例轨迹"
                              className="text-[11px] font-medium px-2 py-0.5 rounded-[4px] bg-[#1e1b4b] text-[#c7d2fe] border border-[#818cf8]/40 flex items-center gap-1"
                            >
                              <span>多拍 BMC 反例{iss.bmcDepthHit ? ` (k=${iss.bmcDepthHit})` : ''}</span>
                            </span>
                          )}
                          {iss.bvCounterexample && (
                            <span
                              title="由 Lean 4 内置 bv_decide SAT 求解器在全位宽 BitVec 空间自动搜出反例（非手选激励）"
                              className="text-[11px] font-medium px-2 py-0.5 rounded-[4px] bg-[#13263d] text-[#93c5fd] border border-[#38bdf8]/40 flex items-center gap-1"
                            >
                              <span>SAT 全位宽反例</span>
                            </span>
                          )}
                          {iss.fuzzCounterexample && (
                            <span
                              title="由 Lean 4 硬件边界+多拍模糊搜索自动搜出的非线性算术反例"
                              className="text-[11px] font-medium px-2 py-0.5 rounded-[4px] bg-[#2a1f10] text-[#fde68a] border border-[#f59e0b]/40 flex items-center gap-1"
                            >
                              <span>边界模糊反例</span>
                            </span>
                          )}
                          {iss.certified === true && (
                            <span
                              title={`已由底层 Lean 4 数学引擎证实（零 sorryAx）：${(iss.theorems || []).map((t) => t.name).join(', ')}`}
                              className="text-[11px] font-medium px-2 py-0.5 rounded-[4px] bg-[#0f2e22] text-[#6ee7b7] border border-[#1f5c43] flex items-center gap-1"
                            >
                              <ShieldCheck className="w-3 h-3" />
                              <span>数学已证实</span>
                            </span>
                          )}
                          {iss.certified === false && (
                            <span className="text-[11px] font-medium px-2 py-0.5 rounded-[4px] bg-[#312510] text-[#fde68a] border border-[#614717]">
                              待复核
                            </span>
                          )}
                          <span
                            className={`text-[11.5px] font-medium px-2 py-0.5 rounded-[4px] ${
                              iss.status === 'resolved'
                                ? 'bg-[#0f2e22] text-[#6ee7b7]'
                                : iss.status === 'deferred'
                                  ? 'bg-[#1c2532] text-[#93a0b2]'
                                  : 'bg-[#2b200d] text-[#fde68a]'
                            }`}
                          >
                            {iss.status === 'resolved'
                              ? '已解决'
                              : iss.status === 'deferred'
                                ? '留作自由度'
                                : '待确认'}
                          </span>
                        </div>
                      </div>

                      <h3 className="text-[15px] font-semibold text-[#f8fafc] mt-2.5 leading-snug">
                        {iss.title}
                      </h3>
                      <p className="text-[13px] text-[#9aa7b8] mt-1 leading-relaxed">
                        {iss.description}
                      </p>

                      {iss.evidenceSummary && (
                        <div className="mt-2.5 text-[12.5px] text-[#bae6fd] pl-3 border-l-2 border-[#38bdf8]">
                          <span className="font-semibold text-[#7dd3fc]">具体反例：</span>
                          {iss.evidenceSummary}
                        </div>
                      )}

                      <WaveformTrace trace={iss.trace} />

                      {/* Technical Lean 4 Proof Details folded cleanly for non-Lean users */}
                      {((iss.theorems || []).length > 0 ||
                        iss.bvCounterexample ||
                        (iss.bmcTrace && iss.bmcTrace.length > 0) ||
                        iss.fuzzCounterexample ||
                        (iss.witnessRaw &&
                          (iss.witnessRaw.a_admits || iss.witnessRaw.b_admits || iss.witnessRaw.admits))) && (
                        <details
                          onClick={(e) => e.stopPropagation()}
                          className="mt-3 rounded-[5px] bg-[#0b1017] border border-[#1c2634] text-[11.5px] text-[#8b97a8]"
                        >
                          <summary className="px-3 py-1.5 cursor-pointer select-none hover:text-[#cbd5e1] flex items-center justify-between">
                            <span>
                              查看底层数学证明细节（Lean 4 · {(iss.theorems || []).length} 条定理
                              {iss.bmcTrace?.length ? ` · 多拍 BMC 轨迹` : ''}
                              {iss.bvCounterexample ? ' · SAT 反例' : ''}
                              {iss.fuzzCounterexample ? ' · 模糊反例' : ''}）
                            </span>
                            <span className="font-mono text-[11px] text-[#64748b]">{meta.formula}</span>
                          </summary>
                          <div className="px-3 pb-2.5 pt-1 border-t border-[#18212e] space-y-2 font-mono text-[11px]">
                            {iss.bmcTrace && iss.bmcTrace.length > 0 && (
                              <div className="p-2 rounded-[4px] bg-[#14132b] border border-[#4338ca]/50 text-[#e0e7ff] space-y-1.5">
                                <div className="text-[11px] font-sans font-semibold text-[#c7d2fe]">
                                  多拍 BMC 自动构造的可达反例轨迹（从复位态 bvInit 出发{iss.bmcDepthHit ? `，第 ${iss.bmcDepthHit} 拍触发分歧` : ''}）：
                                </div>
                                <div className="overflow-x-auto">
                                  <table className="w-full text-left border-collapse text-[10.5px]">
                                    <thead>
                                      <tr className="border-b border-[#312e81] text-[#a5b4fc]">
                                        <th className="py-1 pr-2">拍次</th>
                                        <th className="py-1 pr-2">寄存器状态 (BVState)</th>
                                        <th className="py-1 pr-2">输入激励 (BVInput)</th>
                                        <th className="py-1">输出 (BVOut)</th>
                                      </tr>
                                    </thead>
                                    <tbody>
                                      {iss.bmcTrace.map((row) => (
                                        <tr key={row.cycle} className="border-b border-[#1e1b4b]/80">
                                          <td className="py-1 pr-2 font-semibold text-[#fde68a]">C{row.cycle}</td>
                                          <td className="py-1 pr-2">
                                            {Object.entries(row.state || {}).map(([k, v]) => `${k}=${v}`).join(', ') || '—'}
                                          </td>
                                          <td className="py-1 pr-2 text-[#7dd3fc]">
                                            {Object.entries(row.input || {}).map(([k, v]) => `${k}=${v}`).join(', ') || '—'}
                                          </td>
                                          <td className="py-1 text-[#6ee7b7]">
                                            {Object.entries(row.out || {}).map(([k, v]) => `${k}=${v}`).join(', ') || '—'}
                                            {Object.keys(row.altOut || {}).length > 0 && (
                                              <span className="text-[#fda4af] ml-1.5">
                                                vs {Object.entries(row.altOut).map(([k, v]) => `${k}=${v}`).join(', ')}
                                              </span>
                                            )}
                                          </td>
                                        </tr>
                                      ))}
                                    </tbody>
                                  </table>
                                </div>
                              </div>
                            )}
                            {iss.bvCounterexample && (
                              <div className="p-2 rounded-[4px] bg-[#0e1b2b] border border-[#1f3b5c] text-[#bae6fd] space-y-1">
                                <div className="text-[11px] font-sans font-semibold text-[#7dd3fc]">
                                  SAT 全位宽求解器 (bv_decide) 自动搜出的 BitVec 反例赋值：
                                </div>
                                <div className="flex flex-wrap gap-x-3 gap-y-1">
                                  {Object.entries(iss.bvCounterexample).map(([k, v]) => (
                                    <span key={k}>
                                      <strong className="text-[#fde68a]">{k}</strong> = {v?.display || v?.raw || String(v)}
                                    </span>
                                  ))}
                                </div>
                              </div>
                            )}
                            {iss.fuzzCounterexample && (
                              <div className="p-2 rounded-[4px] bg-[#241b0e] border border-[#78350f]/60 text-[#fef3c7] space-y-1">
                                <div className="text-[11px] font-sans font-semibold text-[#fcd34d]">
                                  非线性边界模糊搜索 (FuzzDiagnose) 搜出的反例：
                                </div>
                                <div className="break-all text-[10.5px]">
                                  {JSON.stringify(iss.fuzzCounterexample)}
                                </div>
                              </div>
                            )}
                            {iss.witnessRaw &&
                              (iss.witnessRaw.a_admits || iss.witnessRaw.b_admits || iss.witnessRaw.admits) && (
                                <div className="text-[#9fb2c7] flex flex-wrap gap-x-3 gap-y-1">
                                  {iss.witnessRaw.a_admits && (
                                    <span>
                                      <strong className="text-[#fde68a]">{iss.witnessRaw.a || 'A'}:</strong>{' '}
                                      {JSON.stringify(iss.witnessRaw.a_admits)}
                                    </span>
                                  )}
                                  {iss.witnessRaw.b_admits && (
                                    <span>
                                      <strong className="text-[#7dd3fc]">{iss.witnessRaw.b || 'B'}:</strong>{' '}
                                      {JSON.stringify(iss.witnessRaw.b_admits)}
                                    </span>
                                  )}
                                  {!iss.witnessRaw.a_admits && iss.witnessRaw.admits && (
                                    <span>
                                      <strong className="text-[#7dd3fc]">admitSet:</strong>{' '}
                                      {JSON.stringify(iss.witnessRaw.admits)}
                                    </span>
                                  )}
                                </div>
                              )}
                            {(iss.theorems || []).length > 0 && (
                              <div className="flex flex-wrap items-center gap-1.5">
                                {iss.witnessCtxLean && (
                                  <span className="px-2 py-0.5 rounded-[3px] bg-[#111720] border border-[#222d3d] text-[#cbd5e1]">
                                    witness: {iss.witnessCtxLean}
                                    {typeof iss.witnessCost === 'number' ? ` (cost=${iss.witnessCost})` : ''}
                                  </span>
                                )}
                                {iss.theorems.map((t, tIdx) => (
                                  <span
                                    key={tIdx}
                                    className={`px-2 py-0.5 rounded-[3px] border ${
                                      t.ok
                                        ? 'bg-[#0c231a] border-[#194b37] text-[#6ee7b7]'
                                        : 'bg-[#361520] border-[#702438] text-[#fda4af]'
                                    }`}
                                    title={`#print axioms ${t.name}: [${(t.axioms || []).join(', ') || 'none'}]`}
                                  >
                                    {t.name} ({t.axioms?.length ? t.axioms.join(',') : 'no axioms'})
                                  </span>
                                ))}
                              </div>
                            )}
                          </div>
                        </details>
                      )}
                    </article>
                  );
                })}

                {/* Judge's Cross-Examination Q&A Band */}
                {(activeRound.questions || []).length > 0 && (
                  <div
                    className={`px-6 py-5 transition-colors space-y-4 ${
                      activeAct === 'waiting_answers'
                        ? 'bg-[#151a22] ring-1 ring-inset ring-[#e5a93c]/40'
                        : 'bg-[#10161e]'
                    }`}
                  >
                    <div className="flex items-center justify-between gap-2">
                      <div className="flex items-center gap-2.5">
                        <PixelSprite rows={PIXEL_ICONS.gavel} scale={2} />
                        <h3 className="font-folio text-[16px] font-semibold text-[#faf8f3]">
                          澄清问答 · Q{activeRound.roundNumber}
                        </h3>
                      </div>
                      <div className="flex items-center gap-2">
                        {(activeRound.questions?.length || 0) > 0 && (
                          <button
                            type="button"
                            onClick={onOpenKraftModal}
                            className="h-7 px-2.5 rounded-[4px] bg-[#efe1c4] hover:bg-[#e5d1a8] border border-[#b89763] text-[#2b1b0e] text-[12px] font-semibold flex items-center gap-1.5 cursor-pointer"
                          >
                            <PixelSprite rows={PIXEL_ICONS.gavel} scale={1.3} />
                            <span>展开问答卡片</span>
                          </button>
                        )}
                        {!isLatestRound && (
                          <span className="text-[12px] text-[#8b97a8]">历史归档</span>
                        )}
                      </div>
                    </div>

                    <div className="space-y-4">
                      {activeRound.questions.map((q) => {
                        const val = answers[q.id] || '';
                        const readOnly = !isLatestRound || Boolean(activeRound.specAfter);
                        return (
                          <div
                            key={q.id}
                            className="p-4 rounded-[6px] bg-[#151c26] border border-[#232f3e] space-y-3"
                          >
                            <div className="flex items-start justify-between gap-2">
                              <div className="flex items-start gap-2.5">
                                <span className="font-mono text-[12px] font-semibold text-[#d4a03a] bg-[#262012] border border-[#544420] px-2 py-0.5 rounded-[4px] shrink-0">
                                  {q.id}
                                </span>
                                <p className="text-[14px] font-medium text-[#f3f6fa] leading-snug">
                                  {q.question}
                                </p>
                              </div>
                              {(q.issueIds || []).length > 0 && (
                                <div className="flex gap-1 shrink-0">
                                  {q.issueIds.map((iid) => (
                                    <button
                                      key={iid}
                                      type="button"
                                      onClick={() => onSelectIssue(iid)}
                                      className="font-mono text-[11px] px-1.5 py-0.5 rounded-[4px] bg-[#1e2937] hover:bg-[#2a394c] text-[#7dd3fc] cursor-pointer"
                                    >
                                      {iid}
                                    </button>
                                  ))}
                                </div>
                              )}
                            </div>

                            {!readOnly && (q.suggestedOptions || []).length > 0 && (
                              <div className="flex flex-wrap gap-2">
                                {q.suggestedOptions.map((opt, idx) => {
                                  const selected = val === opt;
                                  return (
                                    <button
                                      key={idx}
                                      type="button"
                                      onClick={() => setAnswers((prev) => ({ ...prev, [q.id]: opt }))}
                                      className={`text-left text-[12.5px] px-3 py-1.5 rounded-[5px] border transition-colors cursor-pointer ${
                                        selected
                                          ? 'bg-[#faf8f3] border-[#faf8f3] text-[#141413] font-semibold'
                                          : 'bg-[#0f141b] border-[#293546] text-[#cfd8e3] hover:border-[#38bdf8]'
                                      }`}
                                    >
                                      {opt}
                                    </button>
                                  );
                                })}
                              </div>
                            )}

                            {readOnly ? (
                              <div className="rounded-[5px] bg-[#0f291e] border border-[#1f5c43] px-3.5 py-2 text-[13px] text-[#a7f3d0]">
                                <span className="font-semibold text-[#6ee7b7] mr-1.5">已确认回答：</span>
                                {q.answer || '（未填写）'}
                              </div>
                            ) : (
                              <textarea
                                aria-label={`${q.id} 回答输入`}
                                rows={2}
                                value={val}
                                onChange={(e) =>
                                  setAnswers((prev) => ({ ...prev, [q.id]: e.target.value }))
                                }
                                placeholder="点选上方方案，或直接输入你的明确设计意图…"
                                className="w-full rounded-[5px] border border-[#2a3748] bg-[#0b0f14] px-3 py-2 text-[13px] text-[#f3f6fa] placeholder:text-[#64748b] leading-relaxed resize-y"
                              />
                            )}
                          </div>
                        );
                      })}
                    </div>
                  </div>
                )}
              </div>

              {/* Sticky Action Bar — Clear, Guided Single-Path Flow for Non-Lean Users */}
              <div className="px-6 py-3 bg-[#0b0e12] border-t border-[#1f2835] flex items-center justify-between gap-3 flex-wrap shrink-0">
                {isLatestRound && !activeRound.specAfter && (activeRound.questions?.length || 0) > 0 ? (
                  <>
                    <div className="flex items-center gap-3 flex-wrap">
                      <button
                        type="button"
                        onClick={onOpenKraftModal}
                        className="h-8 px-3 rounded-[5px] bg-[#efe1c4] hover:bg-[#e5d1a8] border border-[#b89763] text-[#2b1b0e] text-[12.5px] font-semibold flex items-center gap-1.5 cursor-pointer num shadow-sm"
                        title="打开牛皮纸问答卡片，逐题确认设计意图"
                      >
                        <PixelSprite rows={PIXEL_ICONS.gavel} scale={1.35} />
                        <span>
                          打开问答卡片 ({activeRound.questions.length - unansweredCount}/{activeRound.questions.length})
                        </span>
                      </button>
                      <label className="flex items-center gap-2 text-[12px] text-[#93a0b2] cursor-pointer select-none">
                        <input
                          type="checkbox"
                          checked={autoNextRound}
                          onChange={(e) => setAutoNextRound(e.target.checked)}
                          className="rounded border-[#344254] accent-[#38bdf8]"
                        />
                        <span>更新后自动再查一轮</span>
                      </label>
                    </div>
                    <div className="flex items-center gap-2">
                      <button
                        type="button"
                        onClick={handleSubmit}
                        disabled={isBusy || submitting || unansweredCount === activeRound.questions.length}
                        className="h-8 px-4 rounded-[5px] bg-[#faf8f3] hover:bg-white text-[#141413] text-[12.5px] font-semibold flex items-center gap-1.5 cursor-pointer disabled:opacity-50 num"
                      >
                        {submitting ? (
                          <Loader2 className="w-3.5 h-3.5 animate-spin" />
                        ) : (
                          <Send className="w-3.5 h-3.5" />
                        )}
                        <span>
                          提交回答并更新规格书
                          {unansweredCount > 0 ? ` (还差 ${unansweredCount} 题)` : ''}
                        </span>
                      </button>
                    </div>
                  </>
                ) : (
                  <div className="w-full flex items-center justify-between gap-3 flex-wrap">
                    <span className="text-[12px] text-[#8b97a8] num">
                      {activeRound.specAfter
                        ? `第 ${activeRound.roundNumber} 轮已修改完成 · 生成规格书 N${activeRound.roundNumber}`
                        : '本轮已无待确认问题，可以定稿了'}
                    </span>
                    <div className="flex items-center gap-2">
                      <button
                        type="button"
                        onClick={onStartRound}
                        disabled={isBusy}
                        className="h-8 px-3 rounded-[5px] border border-[#2a3647] bg-[#141a22] hover:bg-[#1d2633] text-[12px] font-medium text-[#edf1f7] cursor-pointer disabled:opacity-50"
                      >
                        再检查一轮
                      </button>
                      <button
                        type="button"
                        onClick={onRunProve}
                        disabled={isBusy}
                        title="自动从定稿规格书中提炼关键功能约束并做数学一致性验证，通过后锁定终版"
                        className="h-8 px-3.5 rounded-[5px] bg-[#34d399] hover:bg-[#4ade80] text-[#052e1c] text-[12px] font-semibold flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
                      >
                        <ShieldCheck className="w-3.5 h-3.5" />
                        <span>最终校验并定稿</span>
                      </button>
                    </div>
                  </div>
                )}
              </div>
            </>
          )}
        </div>
      )}

      {/* TAB 2: LEAN 4 SOURCE */}
      {subTab === 'lean' && (
        <div className="flex-1 min-h-0">
          <LeanCodePanel
            sessionId={session?.id}
            round={activeRound}
            finalLeanSpec={session?.finalLeanSpec}
            hoveredClause={hoveredClause}
          />
        </div>
      )}

      {/* TAB 3: KERNEL PROOF & S_C ⊑ S_T */}
      {subTab === 'proof' && (
        <div className="flex-1 overflow-y-auto scope-scroll divide-y divide-[#1c2430]">
          {!session?.consistencyCheck ? (
            <div className="p-10 text-center">
              <ShieldCheck className="w-10 h-10 text-[#34d399] mx-auto mb-3 opacity-80" />
              <h2 className="text-[16px] font-semibold text-[#edf1f7]">
                最终一致性校验与定稿
              </h2>
              <p className="text-[13px] text-[#93a0b2] max-w-md mx-auto mt-1.5 leading-relaxed">
                当你完成所有问题澄清后，系统会自动从定稿规格书中提炼核心功能要求并用底层数学引擎逐条校验，确认没有隐含逻辑漏洞后锁定终版。
              </p>
              <button
                type="button"
                onClick={onRunProve}
                disabled={isBusy}
                className="mt-5 h-9 px-4 rounded-[6px] bg-[#34d399] hover:bg-[#4ade80] text-[#052e1c] text-[13px] font-semibold inline-flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
              >
                <ShieldCheck className="w-4 h-4" />
                <span>开始最终校验并定稿</span>
              </button>
            </div>
          ) : (
            <>
              <div className="px-6 py-5 bg-[#10161e] space-y-3">
                <div className="flex items-center justify-between gap-2 flex-wrap">
                  <div className="flex items-center gap-2.5">
                    <PixelSprite rows={PIXEL_ICONS.seal} scale={2.2} />
                    <h2 className="text-[16px] font-semibold text-[#f8fafc]">
                      Lean 4 内核验证结果
                    </h2>
                  </div>
                  <div className="flex items-center gap-2">
                    <span
                      className={`text-[12px] font-mono px-2.5 py-0.5 rounded-[4px] font-medium num ${
                        session.consistencyCheck.compileResult?.ok &&
                        !session.consistencyCheck.compileResult?.hasSorry
                          ? 'bg-[#0f2e22] text-[#6ee7b7] border border-[#1f5c43]'
                          : 'bg-[#361520] text-[#fda4af] border border-[#702438]'
                      }`}
                    >
                      {session.consistencyCheck.compileResult?.ok &&
                      !session.consistencyCheck.compileResult?.hasSorry
                        ? `VERIFIED · ${session.consistencyCheck.compileResult.durationMs || 0} ms`
                        : 'CHECK FAILED'}
                    </span>
                    <button
                      type="button"
                      onClick={onRunProve}
                      disabled={isBusy}
                      className="h-7 px-2.5 rounded-[5px] border border-[#2a3647] bg-[#141a22] hover:bg-[#1d2633] text-[12px] text-[#edf1f7] cursor-pointer"
                    >
                      重新验证
                    </button>
                  </div>
                </div>
                {session.consistencyCheck.summary && (
                  <p className="text-[13px] text-[#9aa7b8] leading-relaxed">
                    {session.consistencyCheck.summary}
                  </p>
                )}
                {session.consistencyCheck.transactionSummary && (
                  <div className="text-[12.5px] pl-3 border-l-2 border-[#34d399] text-[#cbd5e1]">
                    <span className="font-semibold text-[#6ee7b7]">事务级抽象 (S_C ⊑ S_T)：</span>
                    {session.consistencyCheck.transactionSummary}
                  </div>
                )}
              </div>

              {/* Theorem Table */}
              <div className="divide-y divide-[#1a222d]">
                {(session.consistencyCheck.properties || []).map((p, idx) => (
                  <div
                    key={idx}
                    className="px-6 py-3 flex items-center justify-between gap-3 hover:bg-[#121821]"
                  >
                    <div className="min-w-0">
                      <div className="flex items-center gap-2 flex-wrap">
                        <code className="text-[13px] font-mono font-semibold text-[#f3f6fa]">
                          {p.name}
                        </code>
                        <span className="text-[11px] font-mono px-1.5 py-0.2 rounded-[3px] bg-[#1a2330] text-[#93a0b2]">
                          {p.kind === 'refinement' ? 'S_C ⊑ S_T' : 'THEOREM'}
                        </span>
                      </div>
                      <div className="text-[12.5px] text-[#8b97a8] mt-0.5">{p.description}</div>
                      {p.status === 'unverified' ? (
                        <div className="text-[11px] font-mono text-[#fda4af] mt-1">
                          #print axioms 缺失：未在 Lean 输出中检测到该定理的公理审计记录
                        </div>
                      ) : (
                        Array.isArray(p.axioms) && (
                          <div className="text-[11px] font-mono text-[#6ee7b7]/85 mt-1">
                            #print axioms: {p.axioms.length > 0 ? `[${p.axioms.join(', ')}]` : 'no axioms (pure kernel)'}
                          </div>
                        )
                      )}
                    </div>
                    <span
                      className={`shrink-0 text-[11.5px] font-mono font-semibold px-2 py-0.5 rounded-[4px] flex items-center gap-1 ${
                        p.status === 'proved'
                          ? 'bg-[#0f2e22] text-[#6ee7b7]'
                          : p.status === 'sorry' || p.status === 'unverified'
                            ? 'bg-[#312510] text-[#fde68a]'
                            : 'bg-[#361520] text-[#fda4af]'
                      }`}
                    >
                      {p.status === 'proved' ? (
                        <CheckCircle2 className="w-3.5 h-3.5" />
                      ) : (
                        <XCircle className="w-3.5 h-3.5" />
                      )}
                      <span>{p.status === 'unverified' ? 'UNVERIFIED' : p.status.toUpperCase()}</span>
                    </span>
                  </div>
                ))}
              </div>

              {/* Complete Lean Proof */}
              <div className="bg-[#0a0d11]">
                <div className="px-6 py-2 bg-[#11161e] border-b border-[#1f2835] text-[12px] font-mono text-[#93a0b2] flex items-center justify-between">
                  <span>ConsistencyProof.lean</span>
                  <span className="text-[#6ee7b7]">
                    {session.consistencyCheck.compileResult?.ok ? 'Exit 0 · Kernel Checked' : 'Diagnostics'}
                  </span>
                </div>
                <pre className="px-6 py-4 text-[12px] font-mono text-[#e6edf3] leading-6 overflow-x-auto max-h-[420px]">
                  {session.consistencyCheck.leanCode}
                </pre>
              </div>
            </>
          )}
        </div>
      )}
    </section>
  );
}
