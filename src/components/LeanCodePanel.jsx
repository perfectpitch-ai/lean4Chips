import React, { useState, useEffect, useMemo, useRef } from 'react';
import {
  AlertTriangle,
  Check,
  CheckCircle2,
  Copy,
  Edit3,
  Link2,
  Loader2,
  Play,
  Terminal,
  XCircle,
} from 'lucide-react';
import { api } from '../api.js';
import { findHighlightedLeanLines } from '../utils/clauseLeanMatcher.js';

export function LeanCodePanel({ sessionId, round, finalLeanSpec, hoveredClause = null }) {
  const items = [];
  if (round) {
    (round.candidates || []).forEach((c) => {
      items.push({
        key: `cand-${c.id}`,
        label: c.id,
        title: c.name,
        subtitle: c.interpretationSummary,
        code: c.leanCode || '',
        compileResult: c.compileResult,
        filename: c.id.endsWith('.lean') ? c.id : `Candidate_${c.id}.lean`,
      });
    });
    if (round.diagnosisHarness) {
      items.push({
        key: 'diagnosis',
        label: 'Diagnosis.lean',
        title: '执行诊断脚本 (Diagnosis Harness)',
        subtitle: round.diagnosisHarness.description,
        code: round.diagnosisHarness.leanCode || '',
        compileResult: round.diagnosisHarness.compileResult,
        filename: 'Diagnosis.lean',
      });
    }
  }
  if (finalLeanSpec?.leanCode) {
    items.push({
      key: 'unified',
      label: 'Unified LeanSpec',
      title: '收敛后的周期级 LeanSpec (S_C)',
      subtitle: '当前澄清版 Spec 对应的可执行参考模型',
      code: finalLeanSpec.leanCode,
      compileResult: finalLeanSpec.compileResult,
      filename: 'UnifiedLeanSpec.lean',
    });
  }

  const [selectedKey, setSelectedKey] = useState(items[0]?.key || '');
  const [editing, setEditing] = useState(false);
  const [liveCode, setLiveCode] = useState('');
  const [liveResult, setLiveResult] = useState(null);
  const [running, setRunning] = useState(false);
  const [copied, setCopied] = useState(false);
  const codeContainerRef = useRef(null);

  const activeItem = items.find((i) => i.key === selectedKey) || items[0] || null;

  const highlightInfo = useMemo(
    () => findHighlightedLeanLines(liveCode, hoveredClause),
    [liveCode, hoveredClause]
  );

  // Smoothly scroll the first highlighted Lean block into center view on Spec hover (debounced 90ms)
  useEffect(() => {
    if (editing || !highlightInfo.firstLine || !codeContainerRef.current) return;
    const t = setTimeout(() => {
      const lineEl = codeContainerRef.current?.querySelector(
        `[data-lean-line="${highlightInfo.firstLine}"]`
      );
      if (lineEl) {
        lineEl.scrollIntoView({ behavior: 'smooth', block: 'center' });
      }
    }, 90);
    return () => clearTimeout(t);
  }, [highlightInfo.firstLine, editing, activeItem?.key]);

  useEffect(() => {
    if (activeItem) {
      setSelectedKey(activeItem.key);
      setLiveCode(activeItem.code);
      setLiveResult(activeItem.compileResult || null);
      setEditing(false);
    }
  }, [activeItem?.key, round?.roundNumber, activeItem?.code]);

  if (!activeItem) {
    return (
      <div className="p-8 text-center text-[13px] text-[#93a0b2]">
        当前轮次尚无 Lean 4 建模文件。启动一轮形式化分析后，这里将展示候选 LeanSpec 与真实编译结果。
      </div>
    );
  }

  async function handleRunLean() {
    setRunning(true);
    try {
      const res = await api.checkLean(liveCode, sessionId, activeItem.filename, round?.roundNumber);
      setLiveResult(res);
    } catch (err) {
      setLiveResult({
        ok: false,
        stderr: err.message,
        diagnostics: [{ severity: 'error', line: 1, col: 1, message: err.message }],
      });
    } finally {
      setRunning(false);
    }
  }

  function handleCopy() {
    navigator.clipboard.writeText(liveCode);
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  }

  const res = liveResult;

  return (
    <div className="flex flex-col h-full bg-[#0c1015]">
      {/* File Tabs & Actions */}
      <div className="px-5 py-2.5 bg-[#12171f] border-b border-[#1f2835] flex items-center justify-between gap-2 flex-wrap shrink-0">
        <div className="flex items-center gap-1.5 flex-wrap">
          {items.map((item) => {
            const isSel = item.key === activeItem.key;
            const ok = item.compileResult?.ok;
            return (
              <button
                key={item.key}
                type="button"
                onClick={() => setSelectedKey(item.key)}
                className={`h-7 px-2.5 rounded-[5px] text-[12px] font-mono font-medium border flex items-center gap-1.5 cursor-pointer transition-colors ${
                  isSel
                    ? 'bg-[#1d2735] text-[#ffffff] border-[#38bdf8]/60'
                    : 'bg-[#0e1217] text-[#93a0b2] border-[#222c38] hover:text-[#edf1f7]'
                }`}
              >
                <span
                  className={`w-1.5 h-1.5 rounded-full ${
                    ok === true
                      ? 'bg-[#34d399]'
                      : ok === false
                        ? 'bg-[#fb7185]'
                        : 'bg-[#64748b]'
                  }`}
                />
                <span>{item.label}</span>
              </button>
            );
          })}
        </div>

        <div className="flex items-center gap-1.5">
          <button
            type="button"
            onClick={() => setEditing((v) => !v)}
            className={`h-7 px-2.5 rounded-[5px] border text-[12px] font-medium flex items-center gap-1 cursor-pointer ${
              editing
                ? 'bg-[#132c38] border-[#38bdf8] text-[#7dd3fc]'
                : 'bg-[#141a22] border-[#273242] text-[#cfd8e3] hover:bg-[#1c2430]'
            }`}
          >
            <Edit3 className="w-3.5 h-3.5" />
            <span>{editing ? '完成编辑' : '编辑代码'}</span>
          </button>
          <button
            type="button"
            onClick={handleRunLean}
            disabled={running}
            className="h-7 px-3 rounded-[5px] bg-[#34d399] hover:bg-[#4ade80] text-[#052e1c] text-[12px] font-semibold flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
          >
            {running ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <Play className="w-3.5 h-3.5" />}
            <span>Lean 4 编译运行</span>
          </button>
          <button
            type="button"
            onClick={handleCopy}
            aria-label="复制 Lean 4 代码"
            className="h-7 w-7 flex items-center justify-center rounded-[5px] border border-[#273242] bg-[#141a22] text-[#93a0b2] hover:text-white cursor-pointer"
          >
            {copied ? <Check className="w-3.5 h-3.5 text-[#34d399]" /> : <Copy className="w-3.5 h-3.5" />}
          </button>
        </div>
      </div>

      {/* Candidate Info Bar */}
      <div className="px-5 py-2.5 border-b border-[#1c2430] bg-[#0f141b] flex items-start justify-between gap-3 shrink-0">
        <div className="min-w-0">
          <div className="text-[13px] font-semibold text-[#edf1f7]">{activeItem.title}</div>
          {activeItem.subtitle && (
            <div className="text-[12px] text-[#93a0b2] mt-0.5">{activeItem.subtitle}</div>
          )}
        </div>
        {res && (
          <div
            className={`shrink-0 px-2.5 py-0.5 rounded-[4px] text-[12px] font-mono font-medium flex items-center gap-1.5 num ${
              res.ok && !res.hasSorry
                ? 'bg-[#0f2e22] text-[#6ee7b7] border border-[#1f5c43]'
                : res.ok && res.hasSorry
                  ? 'bg-[#312510] text-[#fde68a] border border-[#614717]'
                  : 'bg-[#361520] text-[#fda4af] border border-[#702438]'
            }`}
          >
            {res.ok && !res.hasSorry ? (
              <CheckCircle2 className="w-3.5 h-3.5" />
            ) : res.ok && res.hasSorry ? (
              <AlertTriangle className="w-3.5 h-3.5" />
            ) : (
              <XCircle className="w-3.5 h-3.5" />
            )}
            <span>
              {res.ok
                ? res.hasSorry
                  ? `sorry · ${res.durationMs || 0}ms`
                  : `Checked · ${res.durationMs || 0}ms`
                : `Exit ${res.exitCode ?? 1}`}
            </span>
          </div>
        )}
      </div>

      {/* Hover-Synced Spec -> Lean 4 Mapping Banner */}
      {hoveredClause && !editing && (
        <div className="px-5 py-2 bg-[#0d2233] border-b border-[#1d4d6b] flex items-center justify-between gap-3 text-[12px] shrink-0">
          <div className="flex items-center gap-2 min-w-0">
            <Link2 className="w-3.5 h-3.5 text-[#38bdf8] shrink-0" />
            <span className="px-1.5 py-0.2 rounded-[3px] bg-[#163852] text-[#7dd3fc] font-mono text-[11px] font-semibold shrink-0">
              {hoveredClause.id}
            </span>
            <span className="text-[#e0f2fe] truncate" title={hoveredClause.excerpt}>
              {hoveredClause.excerpt || hoveredClause.note}
            </span>
          </div>
          <div className="shrink-0 flex items-center gap-1.5 font-mono text-[11px]">
            {highlightInfo.lineSet.size > 0 ? (
              <>
                <span className="px-1.5 py-0.5 rounded-[3px] bg-[#0f2e22] text-[#6ee7b7] border border-[#1f5c43] num">
                  高亮 {highlightInfo.lineSet.size} 行 (L{highlightInfo.firstLine})
                </span>
                {highlightInfo.matchedSymbols.slice(0, 3).map((sym) => (
                  <span
                    key={sym}
                    className="hidden sm:inline px-1.5 py-0.5 rounded-[3px] bg-[#132638] text-[#93c5fd]"
                  >
                    {sym}
                  </span>
                ))}
              </>
            ) : (
              <span className="text-[#93a0b2]">
                当前文件无直接匹配{activeItem?.label !== 'Partial.lean' ? '（可切回 Partial.lean）' : ''}
              </span>
            )}
          </div>
        </div>
      )}

      {/* Code Area */}
      <div
        ref={codeContainerRef}
        className="flex-1 overflow-y-auto scope-scroll bg-[#0a0d11] text-[#e6edf3] py-4 px-2 sm:px-4"
      >
        {editing ? (
          <textarea
            aria-label="Lean 4 代码编辑器"
            value={liveCode}
            onChange={(e) => setLiveCode(e.target.value)}
            spellCheck={false}
            className="w-full h-full min-h-[320px] px-2 bg-[#0a0d11] text-[#e6edf3] font-mono text-[12.5px] leading-6 focus:outline-none resize-none"
          />
        ) : (
          <div className="font-mono text-[12.5px] leading-6 overflow-x-auto">
            {liveCode.split(/\r?\n/).map((line, idx) => {
              const lineNum = idx + 1;
              const isHit = highlightInfo.lineSet.has(lineNum);
              const isDimmed = hoveredClause && highlightInfo.lineSet.size > 0 && !isHit;
              return (
                <div
                  key={lineNum}
                  data-lean-line={lineNum}
                  className={`flex items-start gap-3 px-2 rounded-[3px] transition-all duration-150 ${
                    isHit
                      ? 'bg-[#0c4a6e]/95 border-l-4 border-[#38bdf8] ring-1 ring-inset ring-[#38bdf8]/45 text-[#ffffff] shadow-[inset_0_0_28px_rgba(56,189,248,0.28)]'
                      : isDimmed
                        ? 'opacity-35 border-l-4 border-transparent'
                        : 'border-l-4 border-transparent hover:bg-[#111822]'
                  }`}
                >
                  <span
                    className={`w-8 text-right select-none shrink-0 num text-[11.5px] ${
                      isHit ? 'text-[#7dd3fc] font-semibold' : 'text-[#4b5b70]'
                    }`}
                  >
                    {lineNum}
                  </span>
                  <span className="whitespace-pre">{line || ' '}</span>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {/* Kernel Output Console */}
      {res && (res.evalOutput || res.stdout || res.stderr || (res.diagnostics || []).length > 0) && (
        <div className="border-t border-[#1f2835] bg-[#10151d] text-[#dce4ee] px-5 py-3 max-h-48 overflow-y-auto scope-scroll shrink-0">
          <div className="flex items-center gap-1.5 text-[12px] font-mono text-[#93a0b2] mb-1.5">
            <Terminal className="w-3.5 h-3.5 text-[#34d399]" />
            <span>Lean 4 Kernel / #eval 输出</span>
          </div>
          {res.evalOutput && (
            <pre className="font-mono text-[12px] leading-5 text-[#6ee7b7] whitespace-pre-wrap mb-1.5">
              {res.evalOutput}
            </pre>
          )}
          {(res.diagnostics || []).length > 0 && (
            <div className="space-y-1.5">
              {res.diagnostics.map((d, idx) => (
                <div
                  key={idx}
                  className={`font-mono text-[12px] px-2.5 py-1.5 rounded-[4px] ${
                    d.severity === 'error'
                      ? 'bg-[#361520] text-[#fda4af] border border-[#702438]'
                      : d.severity === 'warning'
                        ? 'bg-[#312510] text-[#fde68a] border border-[#614717]'
                        : 'bg-[#172130] text-[#7dd3fc]'
                  }`}
                >
                  [{d.severity}] L{d.line}:{d.col} — {d.message}
                </div>
              ))}
            </div>
          )}
          {!res.evalOutput && (res.diagnostics || []).length === 0 && (res.stderr || res.stdout) && (
            <pre className="font-mono text-[12px] text-[#cbd5e1] whitespace-pre-wrap">
              {res.stderr || res.stdout}
            </pre>
          )}
        </div>
      )}
    </div>
  );
}
