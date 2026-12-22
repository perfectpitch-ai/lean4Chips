import React from 'react';
import {
  LARGE_GAVEL,
  LARGE_MAGNIFIER,
  LARGE_QUILL,
  LARGE_WAX_SEAL,
  PIXEL_ICONS,
  PixelSprite,
} from './PixelArt.jsx';

/**
 * 1. Cross-Meridian Bridge FX
 * Act 1 (formalizing) stays calm & uncluttered — handled by inline page-flipping + synchronized Lean emergence!
 * Only Act 4 (revising) sends a gentle revision pulse across the meridian back to the Spec paper.
 */
export function PixelMeridianBridgeFX({ activeAct, leftPct = 44 }) {
  if (activeAct !== 'revising') return null;

  return (
    <div
      style={{ left: `${leftPct}%` }}
      aria-hidden="true"
      className="hidden lg:block absolute top-24 bottom-24 w-0 z-30 pointer-events-none"
    >
      <div
        style={{ top: '32%', animationDirection: 'reverse' }}
        className="absolute -left-5 anim-scroll-fly flex items-center"
      >
        <div className="px-2 py-1 rounded-[4px] border bg-[#e5f4eb] border-[#15803d] text-[#14532d] flex items-center gap-1.5 shadow-[0_4px_12px_rgba(0,0,0,0.2)]">
          <PixelSprite rows={PIXEL_ICONS.quill} scale={1.5} />
          <span className="font-mono text-[11px] font-semibold">更新 Spec</span>
        </div>
      </div>
    </div>
  );
}

/**
 * 2. Left Hemisphere (Spec Paper) Full-Pane 16-bit Pixel Overlays (Acts 3-5)
 * (Act 1 page-flipper and Act 2 red-clause magnifying glass are precision-anchored inline on the exact text!)
 */
export function SpecPaperPixelFX({ activeAct, onOpenKraftModal }) {
  return (
    <div aria-hidden="true" className="absolute inset-0 pointer-events-none overflow-hidden z-20">
      {/* ACT 3: Waiting for Answers — clickable inquiry cue in paper corner */}
      {activeAct === 'waiting_answers' && (
        <button
          type="button"
          onClick={() => onOpenKraftModal?.()}
          className="pointer-events-auto absolute right-6 bottom-5 flex items-center gap-2 px-3 py-1.5 rounded-[5px] bg-[#efe1c4] hover:bg-[#e5d1a8] border-2 border-[#b89763] text-[#2b1b0e] text-[12px] font-semibold cursor-pointer shadow-sm transition-colors"
        >
          <PixelSprite rows={PIXEL_ICONS.gavel} scale={1.6} />
          <span>打开问答卡片 →</span>
        </button>
      )}

      {/* ACT 4: LARGE 16-BIT PIXEL FEATHER QUILL scribbling revisions on the Spec paper */}
      {activeAct === 'revising' && (
        <div className="absolute top-0 left-0 anim-quill-write">
          <div className="relative">
            <PixelSprite rows={LARGE_QUILL} scale={3.6} />
            <div
              style={{ animationDelay: '0s' }}
              className="absolute -left-3 bottom-0 anim-spark-float font-mono text-[11px] font-bold text-[#15803d] bg-[#dcfce7] border border-[#15803d]/40 px-1 rounded-[2px]"
            >
              +修订
            </div>
            <div
              style={{ animationDelay: '0.8s' }}
              className="absolute left-3 -bottom-2 anim-spark-float font-mono text-[11px] font-bold text-[#175c6e]"
            >
              +N1
            </div>
          </div>
        </div>
      )}

      {/* ACT 5: LARGE 16-BIT PIXEL EMERALD WAX SEAL slamming onto the finalized Spec Folio */}
      {activeAct === 'finalized' && (
        <div className="absolute right-7 top-14 anim-wax-slam flex flex-col items-center">
          <div className="relative">
            <PixelSprite rows={LARGE_WAX_SEAL} scale={3.3} />
            <span
              style={{ animationDelay: '0.1s' }}
              className="absolute -top-2 -left-3 anim-spark-float font-mono text-[11px] font-bold text-[#15803d]"
            >
              +
            </span>
            <span
              style={{ animationDelay: '0.7s' }}
              className="absolute -top-3 right-0 anim-spark-float font-mono text-[11px] font-bold text-[#ca8a04]"
            >
              *
            </span>
          </div>
          <span className="mt-0.5 px-2 py-0.5 rounded-[3px] bg-[#14532d] text-[#dcfce7] font-mono text-[11px] font-semibold tracking-tight">
            VERIFIED · 0 sorryAx
          </span>
        </div>
      )}
    </div>
  );
}

/**
 * 3. Right Hemisphere (Obsidian Lean 4 Oscilloscope) Full-Pane 16-bit Pixel Overlays (Acts 2-5)
 * (Act 1 is rendered as a clean, synchronized progressive Lean 4 emergence stream!)
 */
export function ScopePixelFX({ activeAct }) {
  return (
    <div aria-hidden="true" className="absolute inset-0 pointer-events-none overflow-hidden z-20">
      {/* ACT 2: Vertical Pixel Logic Analyzer Scan Cursor */}
      {activeAct === 'diagnosing' && (
        <div className="absolute inset-y-0 left-0 w-full">
          <div className="h-full w-[3px] bg-[#38bdf8]/75 shadow-[0_0_16px_rgba(56,189,248,0.65)] anim-scope-sweep relative">
            <div className="absolute top-14 -left-16 px-1.5 py-0.5 rounded-[3px] bg-[#0b1724] border border-[#38bdf8] font-mono text-[11px] text-[#7dd3fc] whitespace-nowrap flex items-center gap-1">
              <PixelSprite rows={PIXEL_ICONS.magnifier} scale={1.2} />
              <span>S1≠S2</span>
            </div>
          </div>
        </div>
      )}

      {/* ACT 3: 16-BIT PIXEL GAVEL cue above the Action Bar */}
      {activeAct === 'waiting_answers' && (
        <div className="absolute right-6 bottom-16 flex flex-col items-center">
          <div className="relative">
            <div className="absolute -left-4 bottom-2 anim-shock-ring font-mono text-[12px] font-bold text-[#fde047]">
              Q?
            </div>
            <div className="anim-gavel-slam">
              <PixelSprite rows={LARGE_GAVEL} scale={3.1} />
            </div>
          </div>
          <span className="mt-1 px-2 py-0.5 rounded-[3px] bg-[#2b200d] border border-[#e5a93c] font-mono text-[11px] text-[#fde68a]">
            等待确认
          </span>
        </div>
      )}

      {/* ACT 4: Syncing Revised Spec -> LeanSpec */}
      {activeAct === 'revising' && (
        <div className="absolute right-6 bottom-16 px-2.5 py-1.5 rounded-[4px] bg-[#0f2e22]/95 border border-[#34d399] flex items-center gap-2 font-mono text-[11.5px] text-[#6ee7b7]">
          <PixelSprite rows={PIXEL_ICONS.quill} scale={1.6} />
          <span>同步更新 LeanSpec S_C…</span>
        </div>
      )}

      {/* ACT 5: Rising Emerald Kernel-Verified Proof Sparks */}
      {(activeAct === 'proving' || activeAct === 'finalized') && (
        <div className="absolute right-6 bottom-16 flex flex-col items-end gap-2">
          {['0 sorryAx', 'S_C ⊑ S_T', 'Q.E.D.'].map((tag, idx) => (
            <div
              key={tag}
              style={{ animationDelay: `${idx * 0.6}s` }}
              className="anim-spark-float px-2 py-0.5 rounded-[3px] bg-[#0f2e22]/95 border border-[#34d399]/70 font-mono text-[11px] font-semibold text-[#6ee7b7] flex items-center gap-1"
            >
              <PixelSprite rows={PIXEL_ICONS.seal} scale={1.1} />
              <span>{tag}</span>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
