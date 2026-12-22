import React, { useState, useEffect } from 'react';
import { Check, Loader2, Send, X } from 'lucide-react';
import { JUDGE_FRAMES, PIXEL_ICONS, PixelSprite } from './PixelArt.jsx';

export function KraftQuestionModal({
  open,
  round,
  session,
  onClose,
  onSubmitAnswers,
  onDemoProceedToRevise,
  onAnswerProgressChange,
}) {
  const [answers, setAnswers] = useState({});
  const [autoNextRound, setAutoNextRound] = useState(true);
  const [submitting, setSubmitting] = useState(false);
  const [gavelTick, setGavelTick] = useState(0);

  const questions = round?.questions || [];
  const issues = round?.issues || [];
  const isReadOnlyArchive = Boolean(round?.specAfter);

  useEffect(() => {
    if (!open || !round) return;
    const init = {};
    for (const q of round.questions || []) {
      init[q.id] = q.answer || '';
    }
    setAnswers(init);
  }, [open, round?.roundNumber, session?.id]);

  // Animated Pixel Judge slamming gavel in the parchment header
  useEffect(() => {
    if (!open) return;
    const timer = setInterval(() => setGavelTick((t) => t + 1), 320);
    return () => clearInterval(timer);
  }, [open]);

  const answeredCount = questions.filter((q) => (answers[q.id] || '').trim().length > 0).length;

  useEffect(() => {
    if (open) {
      onAnswerProgressChange?.({ answered: answeredCount, total: questions.length });
    }
  }, [open, answeredCount, questions.length, onAnswerProgressChange]);

  if (!open || !round || questions.length === 0) return null;

  const mod = gavelTick % 12;
  const judgePose =
    mod === 1 || mod === 3
      ? 'gavelUp'
      : mod === 2 || mod === 4
        ? 'gavelDown'
        : mod === 9
          ? 'blink'
          : 'idle';

  async function handleConfirm() {
    if (isReadOnlyArchive) {
      // On already-archived demo, let the user experience the smooth transition right into Act 4 (Quill Revision)!
      onDemoProceedToRevise?.();
      return;
    }
    setSubmitting(true);
    try {
      await onSubmitAnswers?.(answers, autoNextRound);
      onClose();
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="kraft-writ-title"
      className="fixed inset-0 z-50 bg-[#080a0e]/70 flex items-center justify-center p-4 sm:p-6 overflow-y-auto"
    >
      <div className="w-full max-w-3xl anim-parchment-unfurl my-auto">
        {/* Top Wooden Scroll Roller (16-bit Pixel Style!) */}
        <div className="h-4 mx-1 rounded-t-[4px] bg-[#6e3b14] border-2 border-[#3e200a] flex items-center justify-between px-1">
          <span className="w-4 h-2 bg-[#d4a03a] border border-[#5c3818] rounded-[1px]" />
          <span className="flex-1 mx-2 h-1 bg-[#9a5926]" />
          <span className="w-4 h-2 bg-[#d4a03a] border border-[#5c3818] rounded-[1px]" />
        </div>

        {/* Main Giant Kraft-Paper Court Inquiry Sheet */}
        <div className="kraft-paper mx-3 px-6 sm:px-8 py-6 text-[#2b1b0e] relative max-h-[82vh] flex flex-col">
          {/* Header: Animated Pixel Judge + Court Writ Title + Red Seal */}
          <div className="pb-4 border-b-2 border-[#b89763] flex items-start justify-between gap-4 shrink-0">
            <div className="flex items-center gap-4 min-w-0">
              <div className="p-2 rounded-[6px] bg-[#e2cea8] border-2 border-[#a88652] shrink-0">
                <PixelSprite rows={JUDGE_FRAMES[judgePose]} scale={2.5} />
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="px-2 py-0.5 rounded-[3px] bg-[#9f1239] text-[#fff1f2] font-mono text-[11px] font-bold tracking-wide">
                    待确认问题 · ROUND {round.roundNumber}
                  </span>
                  <span className="font-mono text-[12px] font-semibold text-[#6b4723] num">
                    已回答 {answeredCount} / {questions.length}
                  </span>
                </div>
                <h2
                  id="kraft-writ-title"
                  className="font-folio text-[21px] sm:text-[23px] font-bold text-[#231409] mt-1 leading-snug"
                >
                  发现 {issues.length} 处规格问题，请确认设计意图
                </h2>
                <p className="text-[12.5px] text-[#5e3f20] mt-0.5">
                  以下问题均已通过底层波形模拟证实存在歧义、遗漏或冲突；选定或填写你的预期后，系统会自动更新左侧规格书。
                </p>
              </div>
            </div>

            <button
              type="button"
              onClick={onClose}
              aria-label="收起问题卡片"
              title="收起弹窗，先查看 Spec 或波形证据"
              className="h-8 px-2.5 rounded-[5px] border-2 border-[#a88652] bg-[#e5d2ad] hover:bg-[#dac194] text-[#3e240e] text-[12px] font-semibold flex items-center gap-1 cursor-pointer shrink-0"
            >
              <X className="w-3.5 h-3.5" />
              <span className="hidden sm:inline">先看证据</span>
            </button>
          </div>

          {/* Scrollable Kraft-Paper Questions List */}
          <div className="flex-1 overflow-y-auto paper-scroll py-5 space-y-5 pr-1">
            {questions.map((q, qIdx) => {
              const val = answers[q.id] || '';
              const linkedIssues = issues.filter((iss) => (q.issueIds || []).includes(iss.id));
              return (
                <div
                  key={q.id}
                  className="p-4 sm:p-5 rounded-[6px] bg-[#f6ebd3] border-2 border-[#c2a370] space-y-3"
                >
                  {/* Question Header + Linked Issue Evidence */}
                  <div className="flex items-start justify-between gap-3 flex-wrap">
                    <div className="flex items-start gap-2.5 min-w-0 flex-1">
                      <span className="font-mono text-[12px] font-bold px-2 py-0.5 rounded-[3px] bg-[#3e240e] text-[#f6ebd3] shrink-0 mt-0.5">
                        {q.id}
                      </span>
                      <p className="text-[15px] font-semibold text-[#1f1208] leading-relaxed">
                        {q.question}
                      </p>
                    </div>
                    {val.trim() && (
                      <span className="px-2 py-0.5 rounded-[3px] bg-[#14532d] text-[#dcfce7] font-mono text-[11px] font-semibold flex items-center gap-1 shrink-0">
                        <Check className="w-3 h-3" /> 已填写
                      </span>
                    )}
                  </div>

                  {/* Linked Spec Excerpt & Lean Witness Snippet */}
                  {linkedIssues.length > 0 && (
                    <div className="pl-3 border-l-2 border-[#9f1239] space-y-1 text-[12px] text-[#5c3a1e]">
                      {linkedIssues.map((iss) => (
                        <div key={iss.id} className="leading-relaxed">
                          <span className="font-mono font-bold text-[#9f1239] mr-1.5">
                            [{iss.id}]
                          </span>
                          <span>{iss.evidenceSummary || iss.title}</span>
                        </div>
                      ))}
                    </div>
                  )}

                  {/* Tactile Kraft Quick-Pick Option Stamps */}
                  {(q.suggestedOptions || []).length > 0 && (
                    <div className="flex flex-wrap gap-2 pt-0.5">
                      {q.suggestedOptions.map((opt, idx) => {
                        const selected = val === opt;
                        return (
                          <button
                            key={idx}
                            type="button"
                            onClick={() => setAnswers((prev) => ({ ...prev, [q.id]: opt }))}
                            className={`text-left text-[13px] px-3 py-1.5 rounded-[5px] border-2 transition-colors cursor-pointer flex items-center gap-1.5 ${
                              selected
                                ? 'bg-[#3e240e] border-[#231409] text-[#faf3e0] font-semibold'
                                : 'bg-[#efe1c4] border-[#b89763] text-[#2b1b0e] hover:bg-[#e5d1a8]'
                            }`}
                          >
                            {selected && <PixelSprite rows={PIXEL_ICONS.seal} scale={1.2} />}
                            <span>{opt}</span>
                          </button>
                        );
                      })}
                    </div>
                  )}

                  {/* Parchment Handwriting Input Area */}
                  <div>
                    <label
                      htmlFor={`kraft-ans-${q.id}`}
                      className="block text-[12px] font-semibold text-[#6b4723] mb-1"
                    >
                      你的回答（第 {qIdx + 1} 项）：
                    </label>
                    <textarea
                      id={`kraft-ans-${q.id}`}
                      rows={2}
                      value={val}
                      onChange={(e) => setAnswers((prev) => ({ ...prev, [q.id]: e.target.value }))}
                      placeholder="选择上方建议选项，或直接输入明确的设计行为…"
                      className="w-full rounded-[5px] border-2 border-[#b89763] bg-[#fbf4e4] focus:bg-[#ffffff] focus:border-[#3e240e] px-3.5 py-2 text-[13.5px] text-[#1f1208] placeholder:text-[#8c6b43] leading-relaxed resize-y"
                    />
                  </div>
                </div>
              );
            })}
          </div>

          {/* Footer: Wax Seal Submit CTA */}
          <div className="pt-4 border-t-2 border-[#b89763] flex items-center justify-between gap-3 flex-wrap shrink-0">
            {!isReadOnlyArchive ? (
              <label className="flex items-center gap-2 text-[12.5px] font-medium text-[#4a2e14] cursor-pointer select-none">
                <input
                  type="checkbox"
                  checked={autoNextRound}
                  onChange={(e) => setAutoNextRound(e.target.checked)}
                  className="rounded border-[#8a5a2b] accent-[#9f1239]"
                />
                <span>更新规格书后，自动再检查一轮是否还有遗漏</span>
              </label>
            ) : (
              <span className="text-[12.5px] font-medium text-[#5e3f20]">
                当前为论文示例回放：可直接编辑体验，点击右侧按钮预览「4 修订」阶段。
              </span>
            )}

            <div className="flex items-center gap-2.5">
              <button
                type="button"
                onClick={onClose}
                className="h-9 px-3.5 rounded-[5px] border-2 border-[#a88652] bg-[#e5d2ad] hover:bg-[#dac194] text-[#2b1b0e] text-[13px] font-semibold cursor-pointer"
              >
                先查看波形
              </button>
              <button
                type="button"
                onClick={handleConfirm}
                disabled={submitting || (!isReadOnlyArchive && answeredCount === 0)}
                className="h-9 px-5 rounded-[5px] bg-[#9f1239] hover:bg-[#881337] border-2 border-[#6b0c25] text-[#fff1f2] text-[13px] font-bold flex items-center gap-2 cursor-pointer disabled:opacity-50"
              >
                {submitting ? (
                  <Loader2 className="w-4 h-4 animate-spin" />
                ) : (
                  <PixelSprite rows={PIXEL_ICONS.quill} scale={1.5} />
                )}
                <span>
                  {isReadOnlyArchive
                    ? '确认并预览修改效果'
                    : '提交回答，更新规格书'}
                </span>
                <Send className="w-3.5 h-3.5" />
              </button>
            </div>
          </div>
        </div>

        {/* Bottom Wooden Scroll Roller */}
        <div className="h-4 mx-1 rounded-b-[4px] bg-[#6e3b14] border-2 border-[#3e200a] flex items-center justify-between px-1">
          <span className="w-4 h-2 bg-[#d4a03a] border border-[#5c3818] rounded-[1px]" />
          <span className="flex-1 mx-2 h-1 bg-[#9a5926]" />
          <span className="w-4 h-2 bg-[#d4a03a] border border-[#5c3818] rounded-[1px]" />
        </div>
      </div>
    </div>
  );
}
