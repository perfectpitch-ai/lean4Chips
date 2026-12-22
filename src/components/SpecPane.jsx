import React, { useState, useMemo, useEffect, useRef } from 'react';
import { diffLines } from 'diff';
import {
  Check,
  ChevronDown,
  ChevronRight,
  Download,
  Edit3,
  FileCode2,
  FileText,
  GitCompare,
  Layers,
  Save,
  Upload,
  X,
} from 'lucide-react';
import {
  JUDGE_FRAMES,
  LARGE_MAGNIFIER,
  PIXEL_ICONS,
  PixelSprite,
  PixelStepProgress,
} from './PixelArt.jsx';
import { SpecPaperPixelFX } from './PixelStageOverlays.jsx';
import {
  computeSpecCoverageSummary,
  evaluateSpecLineCoverage,
  matchSpecLineToClause,
} from '../utils/clauseLeanMatcher.js';
import {
  MathDisplayBlock,
  parseMarkdownBlocks,
  renderInlineRichText,
} from '../utils/mathRenderer.jsx';
import { api } from '../api.js';

// Archival highlighter ink washes on warm paper (#faf8f3)
const TYPE_HIGHLIGHT = {
  ambiguity: 'bg-[#fef08a]/85 border-b-2 border-[#ca8a04] text-[#422006] hover:bg-[#fde047]/80',
  incompleteness: 'bg-[#bae6fd]/75 border-b-2 border-[#0284c7] text-[#082f49] hover:bg-[#7dd3fc]/70',
  contradiction: 'bg-[#fecdd3]/85 border-b-2 border-[#e11d48] text-[#4c0519] hover:bg-[#fda4af]/80',
  bug: 'bg-[#fecdd3]/85 border-b-2 border-[#be123c] text-[#4c0519] hover:bg-[#fda4af]/80',
};

const TYPE_LABEL = {
  ambiguity: '歧义',
  incompleteness: '缺失',
  contradiction: '矛盾',
  bug: 'Bug',
};

function renderInlineMarkdown(segment, keyPrefix) {
  return renderInlineRichText(segment, keyPrefix, { dark: false });
}

function renderLineWithHighlights(
  line,
  issues,
  activeIssueId,
  onSelectIssue,
  lineKey,
  diagnoseFocusIssueId = null
) {
  const matches = [];
  for (const iss of issues || []) {
    const excerpt = (iss.specExcerpt || '').trim();
    if (!excerpt || excerpt.length < 4) continue;
    const idx = line.indexOf(excerpt);
    if (idx !== -1) {
      matches.push({ start: idx, end: idx + excerpt.length, issue: iss });
    }
  }

  if (matches.length === 0) {
    return renderInlineMarkdown(line, lineKey);
  }

  matches.sort((a, b) => a.start - b.start);
  const nonOverlapping = [];
  let cursor = 0;
  for (const m of matches) {
    if (m.start >= cursor) {
      nonOverlapping.push(m);
      cursor = m.end;
    }
  }

  const out = [];
  let pos = 0;
  nonOverlapping.forEach((m, idx) => {
    if (m.start > pos) {
      out.push(
        <React.Fragment key={`${lineKey}-pre-${idx}`}>
          {renderInlineMarkdown(line.slice(pos, m.start), `${lineKey}-p-${idx}`)}
        </React.Fragment>
      );
    }
    const isDiagnoseTarget = diagnoseFocusIssueId && diagnoseFocusIssueId === m.issue.id;
    const isSelected = activeIssueId === m.issue.id;
    const styleCls = isDiagnoseTarget
      ? 'bg-[#fecdd3] border-b-2 border-[#e11d48] text-[#881337] font-semibold ring-2 ring-[#e11d48]/55'
      : TYPE_HIGHLIGHT[m.issue.type] || TYPE_HIGHLIGHT.ambiguity;
    out.push(
      <mark
        key={`${lineKey}-mk-${m.issue.id}`}
        data-issue-mark={m.issue.id}
        onClick={() => onSelectIssue(m.issue.id)}
        title={`${m.issue.id} (${TYPE_LABEL[m.issue.type] || m.issue.type}): ${m.issue.title}`}
        className={`relative inline rounded-[3px] px-1.5 py-0.5 cursor-pointer transition-all ${styleCls} ${
          isSelected && !isDiagnoseTarget ? 'ring-2 ring-[#e11d48] ring-offset-1 issue-flash font-medium' : ''
        }`}
      >
        {renderInlineMarkdown(line.slice(m.start, m.end), `${lineKey}-m-${idx}`)}
        <span
          className={`ml-1.5 font-mono text-[11px] font-bold whitespace-nowrap ${
            isDiagnoseTarget ? 'text-[#be123c]' : ''
          }`}
        >
          [{m.issue.id}·{TYPE_LABEL[m.issue.type] || m.issue.type}]
        </span>
        {/* Anchored 16-bit Pixel Magnifying Glass inspecting THIS EXACT red-marked clause! */}
        {isDiagnoseTarget && (
          <span
            aria-hidden="true"
            className="inline-flex items-center gap-1.5 ml-2 align-middle pointer-events-none select-none"
          >
            <span className="inline-block anim-lens-inspect align-middle">
              <PixelSprite rows={LARGE_MAGNIFIER} scale={2.1} />
            </span>
            <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-[3px] bg-[#be123c] text-[#fff1f2] font-mono text-[11px] font-semibold whitespace-nowrap">
              <PixelSprite rows={PIXEL_ICONS.alert} scale={1.1} />
              <span>发现问题</span>
            </span>
          </span>
        )}
      </mark>
    );
    pos = m.end;
  });

  if (pos < line.length) {
    out.push(
      <React.Fragment key={`${lineKey}-post`}>
        {renderInlineMarkdown(line.slice(pos), `${lineKey}-end`)}
      </React.Fragment>
    );
  }
  return out;
}

function PageFlippingScribe({ stepIndex, total }) {
  const [flipFrame, setFlipFrame] = useState(false);

  useEffect(() => {
    const t = setInterval(() => setFlipFrame((v) => !v), 360);
    return () => clearInterval(t);
  }, []);

  return (
    <div className="flex items-center gap-2 px-2.5 py-1 rounded-[5px] bg-[#faf9f5] border border-[#175c6e]/40 shadow-[0_2px_8px_rgba(23,92,110,0.08)] shrink-0">
      <PixelSprite rows={flipFrame ? JUDGE_FRAMES.flip1 : JUDGE_FRAMES.flip2} scale={1.75} />
      <div className="leading-tight">
        <div className="font-mono text-[11px] font-semibold text-[#175c6e] num">
          解析条款 {stepIndex + 1}/{total}
        </div>
        <div className="text-[11px] text-[#565550]">右栏同步生成 Lean 4</div>
      </div>
    </div>
  );
}

function splitSpecIntoSections(text) {
  const lines = text.split(/\r?\n/);
  const titleLines = [];
  const sections = [];
  let current = null;

  for (const raw of lines) {
    const trimmed = raw.trim();
    if (!current && (trimmed.startsWith('# ') || (!trimmed.startsWith('## ') && sections.length === 0 && titleLines.length < 2))) {
      titleLines.push(raw);
      continue;
    }
    if (trimmed.startsWith('## ')) {
      current = { heading: raw, lines: [raw] };
      sections.push(current);
    } else if (current) {
      current.lines.push(raw);
    } else {
      current = { heading: null, lines: [raw] };
      sections.push(current);
    }
  }

  // Fallback if spec had no ## sections: chunk into 3 readable segments
  if (sections.length === 0 && titleLines.length > 0) {
    const body = titleLines.slice(1);
    const chunkSize = Math.max(1, Math.ceil(body.length / 3));
    for (let i = 0; i < body.length; i += chunkSize) {
      sections.push({ heading: null, lines: body.slice(i, i + chunkSize) });
    }
    return { titleLines: titleLines.slice(0, 1), sections };
  }

  return { titleLines, sections };
}

function EditorialSpecFolio({
  text,
  issues,
  clauseMap = [],
  activeLeanCode = '',
  showCoverage = true,
  activeIssueId,
  hoveredClause = null,
  onHoverClause,
  onSelectIssue,
  onZoomImage,
  isFinalized,
  versionTag,
  isTranslating = false,
  translationStep = 0,
  diagnoseFocusIssueId = null,
}) {
  if (!text) return null;
  const { titleLines, sections } = useMemo(() => splitSpecIntoSections(text), [text]);
  const activeSecIdx = sections.length > 0 ? translationStep % sections.length : -1;
  const focusIssueObj = diagnoseFocusIssueId
    ? (issues || []).find((i) => i.id === diagnoseFocusIssueId)
    : null;

  let sectionCounter = 0;

  function renderSpecLine(rawLine, keyPrefix) {
    const trimmed = rawLine.trim();
    if (!trimmed) return <div key={keyPrefix} className="h-1.5" />;

    const lineHitsFocus =
      focusIssueObj?.specExcerpt && trimmed.includes(focusIssueObj.specExcerpt.trim());
    const cov = evaluateSpecLineCoverage(rawLine, activeLeanCode, clauseMap, issues);
    const matchedClause = cov.clause || matchSpecLineToClause(rawLine, clauseMap, issues);
    const isLineHovered = Boolean(
      hoveredClause &&
        matchedClause &&
        hoveredClause.id === matchedClause.id &&
        hoveredClause.excerpt === matchedClause.excerpt
    );
    const hasLeanToCompare = Boolean(showCoverage && activeLeanCode && activeLeanCode.trim());
    const coverageCls = !hasLeanToCompare
      ? ''
      : cov.status === 'translated'
        ? 'border-l-[3px] border-l-[#10b981] pl-3 -ml-3'
        : cov.status === 'untranslated'
          ? 'border-l-[3px] border-dashed border-l-[#d97706]/80 bg-[#fffbeb]/55 pl-3 pr-2 -mx-3 rounded-r-[4px]'
          : '';
    const hoverProps = matchedClause
      ? {
          onMouseEnter: () => onHoverClause?.(matchedClause),
          classNameHover: isLineHovered
            ? 'bg-[#c7e8f7] border-l-4 border-l-[#0284c7] ring-1 ring-[#0284c7]/40 pl-3 pr-2 -mx-3 rounded-r-[5px] transition-colors'
            : `${coverageCls} hover:bg-[#e1f2fa] rounded-[4px] transition-colors`,
        }
      : { onMouseEnter: () => onHoverClause?.(null), classNameHover: coverageCls };
    const covBadge =
      hasLeanToCompare && !isLineHovered && cov.status === 'untranslated' ? (
        <span
          data-untranslated="true"
          title="当前 Partial.lean 中尚未检测到该条款对应的符号或规则"
          className="ml-2 inline-block px-1.5 py-0.2 rounded-[3px] bg-[#fef3c7] border border-[#f59e0b]/45 text-[#92400e] text-[10.5px] font-medium align-middle whitespace-nowrap"
        >
          未转译
        </span>
      ) : hasLeanToCompare && !isLineHovered && cov.status === 'translated' ? (
        <span
          title={`已在 Partial.lean 中命中 ${cov.hitCount} 行（${cov.matchedSymbols.slice(0, 3).join(', ')}）`}
          className="ml-2 inline-block px-1.5 py-0.2 rounded-[3px] bg-[#dcfce7] border border-[#10b981]/40 text-[#166534] text-[10px] font-medium align-middle whitespace-nowrap"
        >
          已转译
        </span>
      ) : null;

    if (trimmed.startsWith('# ')) {
      return (
        <header
          key={keyPrefix}
          className="pb-3.5 mb-3 border-b-2 border-[#161615] flex items-center justify-between gap-3 flex-wrap"
        >
          <h2 className="font-folio text-[21px] sm:text-[22px] font-bold text-[#161615] leading-snug">
            {renderLineWithHighlights(
              trimmed.slice(2),
              issues,
              activeIssueId,
              onSelectIssue,
              `${keyPrefix}-h1`,
              diagnoseFocusIssueId
            )}
          </h2>
          <span
            className={`font-mono text-[11px] font-semibold px-2 py-0.5 rounded-[3px] border shrink-0 ${
              isFinalized
                ? 'border-[#15803d] text-[#14532d] bg-[#dcfce7]'
                : 'border-[#b8b09c] text-[#57534a] bg-[#f2efe7]'
            }`}
          >
            {versionTag}
          </span>
        </header>
      );
    }

    if (trimmed.startsWith('## ')) {
      sectionCounter++;
      return (
        <h3
          key={keyPrefix}
          className="pt-2 pb-1.5 border-b border-[#e4dfd3] flex items-baseline gap-2.5"
        >
          <span className="font-mono text-[12px] font-semibold text-[#9a7424] num">
            §{sectionCounter}
          </span>
          <span className="font-folio text-[18px] font-semibold text-[#171614]">
            {renderLineWithHighlights(
              trimmed.slice(3),
              issues,
              activeIssueId,
              onSelectIssue,
              `${keyPrefix}-h2`,
              diagnoseFocusIssueId
            )}
          </span>
        </h3>
      );
    }

    if (trimmed.startsWith('### ')) {
      return (
        <h4 key={keyPrefix} className="pt-2.5 text-[14px] font-semibold text-[#171614]">
          {renderLineWithHighlights(
            trimmed.slice(4),
            issues,
            activeIssueId,
            onSelectIssue,
            `${keyPrefix}-h3`,
            diagnoseFocusIssueId
          )}
        </h4>
      );
    }

    if (trimmed.startsWith('#### ')) {
      return (
        <h5 key={keyPrefix} className="pt-2 text-[13.5px] font-semibold text-[#2c2a25]">
          {renderLineWithHighlights(
            trimmed.slice(5),
            issues,
            activeIssueId,
            onSelectIssue,
            `${keyPrefix}-h4`,
            diagnoseFocusIssueId
          )}
        </h5>
      );
    }

    const portMatch = trimmed.match(/^[-*]\s+`([^`]+)`\s*[：:]\s*(.*)$/);
    if (portMatch) {
      return (
        <div
          key={keyPrefix}
          onMouseEnter={hoverProps.onMouseEnter}
          className={`grid grid-cols-[minmax(120px,auto)_1fr] gap-4 py-1.5 border-b border-[#ece7dc] items-baseline ${
            lineHitsFocus
              ? 'bg-[#fff1f2] border-l-[3px] border-l-[#e11d48] pl-3 -ml-3 rounded-r-[4px]'
              : hoverProps.classNameHover
          }`}
        >
          <code className="font-mono text-[12.5px] font-semibold text-[#175c6e]">
            {portMatch[1]}
          </code>
          <div className="text-[13.5px] leading-relaxed text-[#2c2a25] flex items-baseline justify-between gap-2">
            <span className="min-w-0">
              {renderLineWithHighlights(
                portMatch[2],
                issues,
                activeIssueId,
                onSelectIssue,
                `${keyPrefix}-pt`,
                diagnoseFocusIssueId
              )}
            </span>
            {isLineHovered && matchedClause?.leanSymbol ? (
              <span className="shrink-0 font-mono text-[10.5px] px-1.5 py-0.2 rounded-[3px] bg-[#0e7490] text-[#ecfeff]">
                → {matchedClause.leanSymbol.split('/')[0].trim().slice(0, 22)}
              </span>
            ) : (
              covBadge
            )}
          </div>
        </div>
      );
    }

    if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
      return (
        <div
          key={keyPrefix}
          onMouseEnter={hoverProps.onMouseEnter}
          className={`flex items-start gap-2.5 pl-1 ${
            lineHitsFocus
              ? 'bg-[#fff1f2] border-l-[3px] border-[#e11d48] py-1.5 px-3 -mx-3 rounded-r-[5px]'
              : hoverProps.classNameHover
          }`}
        >
          <span className="mt-2.5 w-1.5 h-1.5 rounded-full bg-[#9a7424] shrink-0" aria-hidden="true" />
          <div className="flex-1 min-w-0">
            {renderLineWithHighlights(
              trimmed.slice(2),
              issues,
              activeIssueId,
              onSelectIssue,
              `${keyPrefix}-li`,
              diagnoseFocusIssueId
            )}
            {isLineHovered && matchedClause?.leanSymbol ? (
              <span className="ml-2 inline-block font-mono text-[10.5px] px-1.5 py-0.2 rounded-[3px] bg-[#0e7490] text-[#ecfeff] align-middle">
                → {matchedClause.leanSymbol.split('/')[0].trim().slice(0, 24)}
              </span>
            ) : (
              covBadge
            )}
          </div>
        </div>
      );
    }

    const numMatch = trimmed.match(/^(\d+)\\?\.\s+(.*)$/);
    if (numMatch) {
      return (
        <div
          key={keyPrefix}
          onMouseEnter={hoverProps.onMouseEnter}
          className={`flex items-baseline gap-3 py-1 transition-colors ${
            lineHitsFocus
              ? 'bg-[#fff1f2] border-l-[3px] border-[#e11d48] pl-3 pr-2 py-2 -mx-3 rounded-r-[5px]'
              : hoverProps.classNameHover
          }`}
        >
          <span
            className={`font-mono text-[12px] font-semibold num shrink-0 w-5 text-right ${
              lineHitsFocus ? 'text-[#e11d48]' : isLineHovered ? 'text-[#0284c7]' : 'text-[#787162]'
            }`}
          >
            {numMatch[1]}.
          </span>
          <div className="flex-1 min-w-0">
            {renderLineWithHighlights(
              numMatch[2],
              issues,
              activeIssueId,
              onSelectIssue,
              `${keyPrefix}-ol`,
              diagnoseFocusIssueId
            )}
            {isLineHovered && matchedClause?.leanSymbol ? (
              <span className="ml-2 inline-block font-mono text-[10.5px] px-1.5 py-0.2 rounded-[3px] bg-[#0e7490] text-[#ecfeff] align-middle">
                → {matchedClause.leanSymbol.split('/')[0].trim().slice(0, 24)}
              </span>
            ) : (
              covBadge
            )}
          </div>
        </div>
      );
    }

    if (/^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) {
      return <hr key={keyPrefix} className="my-3 border-t border-[#dcd5c7]" />;
    }

    if (trimmed.startsWith('> ')) {
      return (
        <blockquote
          key={keyPrefix}
          onMouseEnter={hoverProps.onMouseEnter}
          className={`pl-3.5 py-0.5 border-l-2 border-[#9a7424] italic text-[14px] text-[#4a463d] ${
            lineHitsFocus ? 'bg-[#fff1f2] border-l-[#e11d48]' : hoverProps.classNameHover
          }`}
        >
          {renderLineWithHighlights(
            trimmed.slice(2),
            issues,
            activeIssueId,
            onSelectIssue,
            `${keyPrefix}-bq`,
            diagnoseFocusIssueId
          )}
        </blockquote>
      );
    }

    return (
      <p
        key={keyPrefix}
        onMouseEnter={hoverProps.onMouseEnter}
        className={`text-[14.5px] leading-[1.7] text-[#2c2a25] ${
          lineHitsFocus
            ? 'bg-[#fff1f2] border-l-[3px] border-[#e11d48] pl-3 pr-2 py-1.5 -mx-3 rounded-r-[5px]'
            : hoverProps.classNameHover
        }`}
      >
        {renderLineWithHighlights(
          trimmed,
          issues,
          activeIssueId,
          onSelectIssue,
          `${keyPrefix}-p`,
          diagnoseFocusIssueId
        )}
      </p>
    );
  }

  function renderSpecBlocks(lines, blockPrefix) {
    const blocks = parseMarkdownBlocks(lines);
    return blocks.map((blk, bIdx) => {
      const k = `${blockPrefix}-b${bIdx}`;
      if (blk.type === 'image') {
        return (
          <figure
            key={k}
            className="my-3 rounded-[7px] border border-[#d6d0c2] bg-[#f4f2eb] p-2.5 shadow-xs"
          >
            <img
              src={blk.src}
              alt={blk.alt}
              loading="lazy"
              onClick={() => onZoomImage?.({ src: blk.src, alt: blk.alt })}
              title="点击查看大图"
              className="max-h-[420px] max-w-full mx-auto rounded-[4px] bg-white border border-[#e5e0d4] object-contain cursor-zoom-in"
            />
            {blk.alt && (
              <figcaption className="mt-1.5 text-center text-[11.5px] text-[#57534a] flex items-center justify-center gap-2">
                <span>{blk.alt}</span>
                <span className="text-[10.5px] text-[#8a8272]">(点击放大)</span>
              </figcaption>
            )}
          </figure>
        );
      }
      if (blk.type === 'math') {
        return <MathDisplayBlock key={k} expr={blk.expr} dark={false} />;
      }
      if (blk.type === 'code') {
        return (
          <pre
            key={k}
            className="my-2 p-3 rounded-[6px] bg-[#efece4] border border-[#dcd5c7] font-mono text-[12px] leading-5 text-[#1c1b18] overflow-x-auto"
          >
            {blk.code}
          </pre>
        );
      }
      if (blk.type === 'table') {
        return (
          <div
            key={k}
            className="my-2.5 overflow-x-auto rounded-[6px] border border-[#dbd4c5] bg-[#faf9f5]"
          >
            <table className="w-full text-left border-collapse text-[13px]">
              <thead className="bg-[#eeeae0] text-[#171614]">
                <tr>
                  {blk.headers.map((h, hIdx) => (
                    <th
                      key={hIdx}
                      className="px-3 py-1.5 font-semibold border-b border-[#dbd4c5]"
                    >
                      {renderInlineMarkdown(h, `${k}-th-${hIdx}`)}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody className="divide-y divide-[#e8e2d5]">
                {blk.rows.map((row, rIdx) => {
                  const rawRow = blk.rawLines[rIdx + 2] || row.join(' ');
                  const rowCov = evaluateSpecLineCoverage(rawRow, activeLeanCode, clauseMap, issues, {
                    isTableRow: true,
                  });
                  const rowClause = rowCov.clause || matchSpecLineToClause(rawRow, clauseMap, issues);
                  const showRowCov = Boolean(showCoverage && activeLeanCode && activeLeanCode.trim());
                  return (
                    <tr
                      key={rIdx}
                      data-untranslated={showRowCov && rowCov.status === 'untranslated' ? 'true' : undefined}
                      onMouseEnter={() => onHoverClause?.(rowClause)}
                      className={`hover:bg-[#d4eef7] transition-colors ${
                        showRowCov && rowCov.status === 'translated'
                          ? 'bg-[#f0fdf4]/70'
                          : showRowCov && rowCov.status === 'untranslated'
                            ? 'bg-[#fffbeb]/70'
                            : ''
                      }`}
                    >
                      {blk.headers.map((_, cIdx) => (
                        <td
                          key={cIdx}
                          className={`px-3 py-1.5 align-top text-[#2c2a25] ${
                            cIdx === 0 && showRowCov && rowCov.status === 'translated'
                              ? 'border-l-[3px] border-l-[#10b981]'
                              : cIdx === 0 && showRowCov && rowCov.status === 'untranslated'
                                ? 'border-l-[3px] border-l-[#d97706]'
                                : ''
                          }`}
                        >
                          {renderLineWithHighlights(
                            row[cIdx] || '',
                            issues,
                            activeIssueId,
                            onSelectIssue,
                            `${k}-td-${rIdx}-${cIdx}`,
                            diagnoseFocusIssueId
                          )}
                        </td>
                      ))}
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        );
      }
      return renderSpecLine(blk.raw, k);
    });
  }

  return (
    <article
      onMouseLeave={() => onHoverClause?.(null)}
      className="max-w-[66ch] mx-auto space-y-3 text-[14.5px] leading-[1.7] text-[#22201c]"
    >
      {renderSpecBlocks(titleLines, 'title')}

      {sections.map((sec, sIdx) => {
        const isHighlighted = isTranslating && sIdx === activeSecIdx;
        return (
          <div
            key={`sec-${sIdx}`}
            data-translate-sec={sIdx}
            className={`relative rounded-[6px] transition-all duration-300 space-y-2 ${
              isHighlighted
                ? 'bg-[#ccebf7] border-l-4 border-[#0284c7] ring-1 ring-[#0284c7]/35 shadow-sm pl-4 pr-3 py-3 -mx-4'
                : 'py-1'
            }`}
          >
            {/* Right beside the active Spec section: our Pixel Scribe flipping archival pages! */}
            {isHighlighted && (
              <div className="flex items-center justify-end mb-1">
                <PageFlippingScribe stepIndex={sIdx} total={sections.length} />
              </div>
            )}
            {renderSpecBlocks(sec.lines, `s${sIdx}`)}
          </div>
        );
      })}
    </article>
  );
}

export function SpecPane({
  session,
  selectedRoundIndex,
  showingProof,
  activeIssueId,
  hoveredClause = null,
  onHoverClause,
  activeAct,
  translationStep = 0,
  diagnoseFocusIssueId = null,
  onOpenKraftModal,
  onSelectIssue,
  onSaveSpecEdit,
}) {
  const [tab, setTab] = useState('spec');
  const [diffBase, setDiffBase] = useState('prev');
  const [clauseDrawerOpen, setClauseDrawerOpen] = useState(false);
  const [showCoverage, setShowCoverage] = useState(true);
  const [zoomImage, setZoomImage] = useState(null);
  const untranslatedCursorRef = useRef(-1);
  const [draftSpec, setDraftSpec] = useState('');
  const [saving, setSaving] = useState(false);
  const specContainerRef = useRef(null);
  const fileInputRef = useRef(null);

  const rounds = session?.rounds || [];
  const selectedRound =
    selectedRoundIndex >= 0 && selectedRoundIndex < rounds.length
      ? rounds[selectedRoundIndex]
      : null;

  const { versionTag, displayedSpec, previousSpec, diffSummary, issuesToHighlight } = useMemo(() => {
    if (!session) {
      return {
        versionTag: 'SPEC',
        displayedSpec: '',
        previousSpec: '',
        diffSummary: null,
        issuesToHighlight: [],
      };
    }

    if (selectedRoundIndex === -1 && !showingProof) {
      return {
        versionTag: 'REV N0 · 原始稿',
        displayedSpec: session.originalSpec,
        previousSpec: session.originalSpec,
        diffSummary: null,
        issuesToHighlight: rounds[0]?.issues || [],
      };
    }

    if (showingProof || !selectedRound) {
      const lastRevised = [...rounds].reverse().find((r) => r.specAfter);
      const revNum = rounds.filter((r) => r.specAfter).length;
      return {
        versionTag: session.status === 'finalized' ? `VERIFIED · N${revNum}` : `REV N${revNum}`,
        displayedSpec: session.currentSpec,
        previousSpec:
          diffBase === 'origin'
            ? session.originalSpec
            : lastRevised?.specBefore || session.originalSpec,
        diffSummary: lastRevised?.specDiffSummary || null,
        issuesToHighlight: [],
      };
    }

    // During Act 2 (diagnosing) or Act 3 (waiting_answers), ALWAYS show specBefore (where the suspect excerpts live!) so bugs are vividly marked in red!
    const inspectOriginalForIssues =
      (activeAct === 'diagnosing' || activeAct === 'waiting_answers') &&
      selectedRound &&
      (selectedRound.issues || []).length > 0;

    if (inspectOriginalForIssues) {
      return {
        versionTag: `REV N${selectedRound.roundNumber - 1} · 标记问题 (${selectedRound.issues.length})`,
        displayedSpec: selectedRound.specBefore,
        previousSpec: session.originalSpec,
        diffSummary: null,
        issuesToHighlight: selectedRound.issues || [],
      };
    }

    const hasRevised = Boolean(selectedRound.specAfter);
    const displayed = hasRevised ? selectedRound.specAfter : selectedRound.specBefore;
    const prev = diffBase === 'origin' ? session.originalSpec : selectedRound.specBefore;
    return {
      versionTag: hasRevised
        ? `REV N${selectedRound.roundNumber} · 已修订`
        : `REV N${selectedRound.roundNumber - 1} · 诊断中`,
      displayedSpec: displayed,
      previousSpec: prev,
      diffSummary: selectedRound.specDiffSummary,
      issuesToHighlight: hasRevised ? [] : selectedRound.issues || [],
    };
  }, [session, selectedRoundIndex, showingProof, selectedRound, diffBase, rounds, activeAct]);

  const activeLeanCode = useMemo(() => {
    const isLive = ['formalizing', 'diagnosing', 'revising', 'proving'].includes(session?.status);
    if (isLive && session?.liveProgress?.liveLeanCode) {
      return session.liveProgress.liveLeanCode;
    }
    return (
      selectedRound?.candidates?.find((c) => c.id === 'Partial.lean')?.leanCode ||
      selectedRound?.candidates?.[0]?.leanCode ||
      session?.liveProgress?.liveLeanCode ||
      ''
    );
  }, [session?.status, session?.liveProgress?.liveLeanCode, selectedRound]);

  const coverageSummary = useMemo(
    () =>
      computeSpecCoverageSummary(
        displayedSpec,
        activeLeanCode,
        selectedRound?.clauseMap || [],
        issuesToHighlight
      ),
    [displayedSpec, activeLeanCode, selectedRound?.clauseMap, issuesToHighlight]
  );

  useEffect(() => {
    setDraftSpec(session?.currentSpec || '');
  }, [session?.id, session?.currentSpec]);

  useEffect(() => {
    if (!activeIssueId || !specContainerRef.current) return;
    const el = specContainerRef.current.querySelector(`[data-issue-mark="${activeIssueId}"]`);
    if (el) {
      el.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }, [activeIssueId, displayedSpec]);

  const diffChunks = useMemo(() => {
    if (!previousSpec || !displayedSpec) return [];
    return diffLines(previousSpec, displayedSpec);
  }, [previousSpec, displayedSpec]);

  const hasDiffChanges = diffChunks.some((c) => c.added || c.removed);

  function downloadFile(filename, content) {
    const blob = new Blob([content], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    a.click();
    URL.revokeObjectURL(url);
  }

  async function handleSave() {
    if (!draftSpec.trim()) return;
    setSaving(true);
    try {
      await onSaveSpecEdit(draftSpec);
      setTab('spec');
    } finally {
      setSaving(false);
    }
  }

  async function handleFileUpload(e) {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    try {
      const res = await api.parseSpecFile(file);
      if (res?.text) {
        setDraftSpec(res.text);
        setTab('edit');
      }
    } catch {
      // fallback to plain text
      const reader = new FileReader();
      reader.onload = () => {
        if (typeof reader.result === 'string') {
          setDraftSpec(reader.result);
          setTab('edit');
        }
      };
      reader.readAsText(file);
    }
  }

  return (
    <section
      aria-label="左侧硬件规格卷宗"
      className="flex flex-col h-full bg-[var(--paper-bg)] text-[var(--paper-ink)] min-w-0"
    >
      {/* Editorial Paper Header Bar */}
      <div className="px-6 pt-2.5 border-b border-[var(--paper-rule)] flex items-end justify-between gap-3 bg-[var(--paper-bg)] shrink-0">
        <div className="flex items-center gap-5 min-w-0">
          <button
            type="button"
            onClick={() => setTab('spec')}
            className={`pb-2.5 text-[13px] font-medium border-b-2 -mb-px flex items-center gap-1.5 transition-colors cursor-pointer shrink-0 ${
              tab === 'spec'
                ? 'border-[#171614] text-[#171614] font-semibold'
                : 'border-transparent text-[#696357] hover:text-[#171614]'
            }`}
          >
            <FileText className="w-3.5 h-3.5" />
            <span>规格文档</span>
          </button>
          <button
            type="button"
            onClick={() => setTab('diff')}
            className={`pb-2.5 text-[13px] font-medium border-b-2 -mb-px flex items-center gap-1.5 transition-colors cursor-pointer shrink-0 ${
              tab === 'diff'
                ? 'border-[#171614] text-[#171614] font-semibold'
                : 'border-transparent text-[#696357] hover:text-[#171614]'
            }`}
          >
            <GitCompare className="w-3.5 h-3.5" />
            <span>修改对比</span>
            {hasDiffChanges && <span className="w-1.5 h-1.5 rounded-full bg-[#15803d]" />}
          </button>
          <button
            type="button"
            onClick={() => {
              setDraftSpec(session?.currentSpec || '');
              setTab('edit');
            }}
            className={`pb-2.5 text-[13px] font-medium border-b-2 -mb-px flex items-center gap-1.5 transition-colors cursor-pointer shrink-0 ${
              tab === 'edit'
                ? 'border-[#171614] text-[#171614] font-semibold'
                : 'border-transparent text-[#696357] hover:text-[#171614]'
            }`}
          >
            <Edit3 className="w-3.5 h-3.5" />
            <span>手动编辑</span>
          </button>
        </div>

        <div className="flex items-center gap-1 pb-2 shrink-0">
          <input
            ref={fileInputRef}
            type="file"
            accept=".pdf,.docx,.md,.txt,.spec,.rst"
            onChange={handleFileUpload}
            className="hidden"
          />
          <button
            type="button"
            onClick={() => fileInputRef.current?.click()}
            aria-label="导入 Spec 文件"
            title="导入 PDF / Word (.docx) / Markdown / TXT"
            className="h-7 w-7 flex items-center justify-center rounded-[5px] text-[#57534a] hover:text-[#171614] hover:bg-[#ebe6da] cursor-pointer"
          >
            <Upload className="w-3.5 h-3.5" />
          </button>
          <button
            type="button"
            onClick={() =>
              downloadFile(`${session?.id || 'spec'}_clarified.md`, session?.currentSpec || '')
            }
            aria-label="导出 Spec"
            title="导出 Spec (.md)"
            className="h-7 w-7 flex items-center justify-center rounded-[5px] text-[#57534a] hover:text-[#171614] hover:bg-[#ebe6da] cursor-pointer"
          >
            <Download className="w-3.5 h-3.5" />
          </button>
          {session?.finalLeanSpec?.leanCode && (
            <button
              type="button"
              onClick={() =>
                downloadFile(
                  `${session?.id || 'spec'}_LeanSpec.lean`,
                  session.finalLeanSpec.leanCode
                )
              }
              title="导出冻结的 LeanSpec (.lean)"
              className="h-7 px-2 flex items-center gap-1 rounded-[5px] border border-[#b6d7c3] bg-[#e5f4eb] text-[#14532d] text-[12px] font-mono font-medium hover:bg-[#d5eddf] cursor-pointer"
            >
              <FileCode2 className="w-3.5 h-3.5" />
              <span>.lean</span>
            </button>
          )}
        </div>
      </div>

      {/* Main Paper Canvas + Full-Pane 16-bit Pixel Overlays */}
      <div className="flex-1 min-h-0 relative flex flex-col">
        {tab !== 'edit' && (
          <SpecPaperPixelFX activeAct={activeAct} onOpenKraftModal={onOpenKraftModal} />
        )}
        <div ref={specContainerRef} className="flex-1 overflow-y-auto paper-scroll px-7 sm:px-9 py-6">
        {/* Synchronized Pixel-Art Act Feedback Strip on the Spec Paper */}
        {activeAct === 'revising' && tab !== 'edit' && (
          <div className="max-w-[66ch] mx-auto mb-4 px-3.5 py-2 rounded-[5px] bg-[#e5f4eb] border border-[#86efac] flex items-center justify-between gap-3 text-[12.5px] text-[#14532d]">
            <div className="flex items-center gap-2.5 min-w-0">
              <PixelSprite rows={PIXEL_ICONS.quill} scale={2} />
              <span className="font-medium truncate">
                正在根据确认结果修订 Spec，完成后可在「修订 Diff」中逐行对比…
              </span>
            </div>
            <PixelStepProgress active color="#15803d" />
          </div>
        )}
        {activeAct === 'diagnosing' && tab === 'spec' && (
          <div className="max-w-[66ch] mx-auto mb-4 px-3.5 py-2 rounded-[5px] bg-[#e6f2f5] border border-[#a5d8e6] flex items-center justify-between gap-3 text-[12.5px] text-[#114957]">
            <div className="flex items-center gap-2.5 min-w-0">
              <PixelSprite rows={PIXEL_ICONS.magnifier} scale={2} />
              <span className="font-medium truncate">
                正在核对左侧 Spec 条款与右侧 Lean 4 反例见证…
              </span>
            </div>
            <PixelStepProgress active color="#175c6e" />
          </div>
        )}

        {/* Editorial Margin Callout for Round Revision Summary */}
        {diffSummary && tab !== 'edit' && (
          <div className="max-w-[66ch] mx-auto mb-5 pl-3.5 border-l-2 border-[#15803d] text-[12.5px] leading-relaxed text-[#3f3c35]">
            <div className="font-semibold text-[#14532d] flex items-center gap-1.5 mb-0.5">
              <Check className="w-3.5 h-3.5" />
              <span>本轮修订摘要</span>
            </div>
            <p>{diffSummary}</p>
          </div>
        )}

        {/* Real-Time Spec-to-Lean Translation Coverage Progress Bar */}
        {tab === 'spec' && activeLeanCode && coverageSummary.total > 0 && (
          <div className="max-w-[66ch] mx-auto mb-4 px-3.5 py-2.5 rounded-[6px] border border-[#d6d0c2] bg-[#f2f0e9] space-y-1.5">
            <div className="flex items-center justify-between gap-2 flex-wrap text-[12px]">
              <div className="flex items-center gap-2 font-medium text-[#1e1d1a] flex-wrap">
                <span>转译覆盖：</span>
                <span className="px-1.5 py-0.2 rounded-[3px] bg-[#dcfce7] text-[#166534] font-semibold num">
                  已转译 {coverageSummary.translated}
                </span>
                {coverageSummary.untranslated > 0 ? (
                  <button
                    type="button"
                    onClick={() => {
                      const nodes = scrollRef.current?.querySelectorAll('[data-untranslated="true"]');
                      if (!nodes || nodes.length === 0) return;
                      const nextIdx = (untranslatedCursorRef.current + 1) % nodes.length;
                      untranslatedCursorRef.current = nextIdx;
                      nodes[nextIdx].scrollIntoView({ behavior: 'smooth', block: 'center' });
                    }}
                    title="点击定位到下一条未转译条款"
                    className="px-1.5 py-0.2 rounded-[3px] bg-[#fef3c7] hover:bg-[#fde68a] text-[#92400e] font-semibold num cursor-pointer transition-colors"
                  >
                    未转译 {coverageSummary.untranslated} ↗
                  </button>
                ) : (
                  <span className="px-1.5 py-0.2 rounded-[3px] bg-[#dcfce7] text-[#166534] font-semibold">
                    全部覆盖
                  </span>
                )}
                <span className="font-mono text-[#57534a] num">
                  ({coverageSummary.pct}%)
                </span>
              </div>
              <button
                type="button"
                onClick={() => setShowCoverage((v) => !v)}
                className="h-6 px-2 rounded-[4px] border border-[#cfc8b8] bg-[#faf8f3] hover:bg-white text-[11px] font-medium text-[#4a463d] cursor-pointer"
              >
                {showCoverage ? '隐藏转译标记' : '显示转译标记'}
              </button>
            </div>
            <div className="h-1.5 w-full rounded-full bg-[#e3ddd0] overflow-hidden">
              <div
                className="h-full bg-[#10b981] transition-all duration-300"
                style={{ width: `${coverageSummary.pct}%` }}
              />
            </div>
          </div>
        )}

        {/* Clause-to-Lean Traceability & Coverage Drawer */}
        {tab === 'spec' && (selectedRound?.clauseMap || []).length > 0 && (
          <div className="max-w-[66ch] mx-auto mb-5 rounded-[6px] border border-[#dcd6c8] bg-[#f3f1ea] overflow-hidden">
            <button
              type="button"
              onClick={() => setClauseDrawerOpen((v) => !v)}
              className="w-full px-3.5 py-2 flex items-center justify-between gap-2 text-left hover:bg-[#ebe7dc] transition-colors cursor-pointer"
            >
              <div className="flex items-center gap-2 text-[12px] font-semibold text-[#23211d] min-w-0">
                {clauseDrawerOpen ? (
                  <ChevronDown className="w-3.5 h-3.5 text-[#57534a] shrink-0" />
                ) : (
                  <ChevronRight className="w-3.5 h-3.5 text-[#57534a] shrink-0" />
                )}
                <Layers className="w-3.5 h-3.5 text-[#175c6e] shrink-0" />
                <span className="truncate">
                  需求覆盖检查 · 已解析 {selectedRound.clauseMap.length} 条规格条款
                </span>
              </div>
              <div className="hidden sm:flex items-center gap-1.5 text-[11px] font-mono shrink-0">
                <span className="px-1.5 py-0.5 rounded-[3px] bg-[#e5f4eb] text-[#14532d]">
                  明确 {selectedRound.clauseMap.filter((c) => c.kind === 'deterministic' || c.kind === 'property').length}
                </span>
                <span className="px-1.5 py-0.5 rounded-[3px] bg-[#fef3c7] text-[#92400e]">
                  歧义 {selectedRound.clauseMap.filter((c) => c.kind === 'choice').length}
                </span>
                <span className="px-1.5 py-0.5 rounded-[3px] bg-[#e0f2fe] text-[#075985]">
                  遗漏 {selectedRound.clauseMap.filter((c) => c.kind === 'hole').length}
                </span>
              </div>
            </button>

            {clauseDrawerOpen && (
              <div className="border-t border-[#dcd6c8] divide-y divide-[#e5e0d4] bg-[#faf9f5]">
                {selectedRound.clauseMap.map((cl) => {
                  const kindStyle =
                    cl.kind === 'choice'
                      ? 'bg-[#fef3c7] text-[#92400e] border-[#f59e0b]/40'
                      : cl.kind === 'hole'
                        ? 'bg-[#e0f2fe] text-[#075985] border-[#0284c7]/40'
                        : cl.kind === 'property'
                          ? 'bg-[#ede9fe] text-[#5b21b6] border-[#7c3aed]/35'
                          : 'bg-[#e5f4eb] text-[#14532d] border-[#15803d]/35';
                  const kindLabel =
                    cl.kind === 'choice'
                      ? '存在歧义'
                      : cl.kind === 'hole'
                        ? '存在遗漏'
                        : cl.kind === 'property'
                          ? '全局约束'
                          : '已明确';
                  return (
                    <div
                      key={cl.id}
                      onMouseEnter={() => onHoverClause?.(cl)}
                      onMouseLeave={() => onHoverClause?.(null)}
                      className={`px-3.5 py-2.5 text-[12px] space-y-1 cursor-pointer transition-colors ${
                        hoveredClause?.id === cl.id ? 'bg-[#e3f2f7]' : 'hover:bg-[#f0f5f7]'
                      }`}
                    >
                      <div className="flex items-center justify-between gap-2 flex-wrap">
                        <div className="flex items-center gap-1.5 flex-wrap">
                          <span className="font-mono font-bold text-[#171614]">{cl.id}</span>
                          <span className={`px-1.5 py-0.2 rounded-[3px] border text-[10.5px] font-medium ${kindStyle}`}>
                            {kindLabel}
                          </span>
                          {cl.leanSymbol && (
                            <code className="font-mono text-[11px] px-1.5 py-0.2 rounded-[3px] bg-[#ebe6da] text-[#175c6e]">
                              {cl.leanSymbol}
                            </code>
                          )}
                        </div>
                        {cl.section && (
                          <span className="text-[11px] font-mono text-[#787162]">{cl.section}</span>
                        )}
                      </div>
                      {cl.excerpt && (
                        <div className="text-[11.5px] text-[#57534a] font-mono truncate" title={cl.excerpt}>
                          “{cl.excerpt}”
                        </div>
                      )}
                      {cl.note && <div className="text-[12px] text-[#2c2a25] leading-relaxed">{cl.note}</div>}
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        )}

        {/* Highlight Legend when excerpts are active */}
        {tab === 'spec' && issuesToHighlight.length > 0 && (
          <div className="max-w-[66ch] mx-auto mb-5 pb-2.5 border-b border-dashed border-[#dcd6c8] flex items-center flex-wrap gap-3.5 text-[12px] text-[#57534a]">
            <span>点击高亮条款定位右侧诊断：</span>
            <span className="inline-flex items-center gap-1.5 text-[#171614]">
              <span className="w-3 h-2 rounded-[2px] bg-[#fde047] border border-[#ca8a04]" /> 歧义
            </span>
            <span className="inline-flex items-center gap-1.5 text-[#171614]">
              <span className="w-3 h-2 rounded-[2px] bg-[#bae6fd] border border-[#0284c7]" /> 缺失
            </span>
            <span className="inline-flex items-center gap-1.5 text-[#171614]">
              <span className="w-3 h-2 rounded-[2px] bg-[#fecdd3] border border-[#e11d48]" /> 矛盾 / Bug
            </span>
          </div>
        )}

        {tab === 'spec' && (
          <EditorialSpecFolio
            text={displayedSpec}
            issues={issuesToHighlight}
            clauseMap={selectedRound?.clauseMap || []}
            activeLeanCode={activeLeanCode}
            showCoverage={showCoverage}
            activeIssueId={activeIssueId}
            hoveredClause={hoveredClause}
            onHoverClause={onHoverClause}
            onSelectIssue={onSelectIssue}
            onZoomImage={setZoomImage}
            isFinalized={session?.status === 'finalized'}
            versionTag={versionTag}
            isTranslating={activeAct === 'formalizing'}
            translationStep={translationStep}
            diagnoseFocusIssueId={diagnoseFocusIssueId}
          />
        )}

        {tab === 'diff' && (
          <div className="max-w-[68ch] mx-auto space-y-4">
            <div className="flex items-center justify-between gap-2 flex-wrap">
              <div className="flex items-center gap-2 text-[12px] text-[#57534a]">
                <span>对比基准：</span>
                <button
                  type="button"
                  onClick={() => setDiffBase('prev')}
                  className={`h-7 px-2.5 rounded-[5px] border text-[12px] font-medium cursor-pointer ${
                    diffBase === 'prev'
                      ? 'bg-[#171614] text-[#faf8f3] border-[#171614]'
                      : 'bg-[#f2efe7] text-[#171614] border-[#d8d0c0]'
                  }`}
                >
                  上一轮 (Nk-1)
                </button>
                <button
                  type="button"
                  onClick={() => setDiffBase('origin')}
                  className={`h-7 px-2.5 rounded-[5px] border text-[12px] font-medium cursor-pointer ${
                    diffBase === 'origin'
                      ? 'bg-[#171614] text-[#faf8f3] border-[#171614]'
                      : 'bg-[#f2efe7] text-[#171614] border-[#d8d0c0]'
                  }`}
                >
                  原始稿 (N0)
                </button>
              </div>
              {!hasDiffChanges && <span className="text-[12px] text-[#696357]">与对比基准完全一致</span>}
            </div>

            <div className="border-t border-b border-[#dcd6c8] font-mono text-[12px] divide-y divide-[#ece7dc]/60">
              {diffChunks.map((part, idx) => {
                const lines = part.value.replace(/\n$/, '').split('\n');
                const cls = part.added
                  ? 'bg-[#dcfce7]/85 text-[#14532d] border-l-3 border-[#15803d]'
                  : part.removed
                    ? 'bg-[#ffe4e6]/85 text-[#881337] border-l-3 border-[#e11d48] line-through'
                    : 'bg-transparent text-[#57534a] border-l-3 border-transparent';
                const prefix = part.added ? '+' : part.removed ? '-' : ' ';
                return lines.map((line, lIdx) => (
                  <div key={`${idx}-${lIdx}`} className={`px-3 py-1 whitespace-pre-wrap ${cls}`}>
                    <span className="inline-block w-4 select-none opacity-70">{prefix}</span>
                    {line || ' '}
                  </div>
                ));
              })}
            </div>
          </div>
        )}

        {tab === 'edit' && (
          <div className="max-w-[68ch] mx-auto flex flex-col h-full gap-3">
            <label htmlFor="spec-folio-editor" className="text-[13px] font-semibold text-[#171614]">
              编辑当前自然语言 Spec（支持 Markdown）
            </label>
            <textarea
              id="spec-folio-editor"
              value={draftSpec}
              onChange={(e) => setDraftSpec(e.target.value)}
              className="flex-1 w-full min-h-[420px] p-4 rounded-[6px] border border-[#cfc8b8] bg-[#ffffff] font-mono text-[13px] leading-6 text-[#171614] resize-none"
            />
            <div className="flex items-center justify-end gap-2">
              <button
                type="button"
                onClick={() => setTab('spec')}
                className="h-8 px-3 rounded-[6px] border border-[#cfc8b8] bg-[#f2efe7] text-[12px] font-medium text-[#171614] hover:bg-[#e6e0d2] flex items-center gap-1 cursor-pointer"
              >
                <X className="w-3.5 h-3.5" /> 取消
              </button>
              <button
                type="button"
                onClick={handleSave}
                disabled={saving}
                className="h-8 px-3.5 rounded-[6px] bg-[#171614] hover:bg-[#2c2a25] text-[#faf8f3] text-[12px] font-medium flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
              >
                <Save className="w-3.5 h-3.5" />
                <span>{saving ? '保存中…' : '保存更改'}</span>
              </button>
            </div>
          </div>
        )}
        </div>
      </div>
      {zoomImage && (
        <div
          role="dialog"
          aria-modal="true"
          onClick={() => setZoomImage(null)}
          className="fixed inset-0 z-50 bg-black/80 flex flex-col items-center justify-center p-6 cursor-zoom-out"
        >
          <img
            src={zoomImage.src}
            alt={zoomImage.alt}
            onClick={(e) => e.stopPropagation()}
            className="max-h-[85vh] max-w-[92vw] rounded-[6px] bg-white shadow-2xl object-contain cursor-default"
          />
          {zoomImage.alt && (
            <div className="mt-3 px-3 py-1 rounded-[4px] bg-[#141a22]/90 text-[12.5px] text-[#e2e8f0]">
              {zoomImage.alt} · 点击空白处关闭
            </div>
          )}
        </div>
      )}
    </section>
  );
}
