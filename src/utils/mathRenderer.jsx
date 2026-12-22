import React from 'react';
import katex from 'katex';

/**
 * Render LaTeX expression safely via KaTeX without ever crashing on malformed formulas.
 */
function renderKatexHtml(expr, displayMode = false) {
  try {
    return katex.renderToString(String(expr || '').trim(), {
      displayMode,
      throwOnError: false,
      strict: 'ignore',
      trust: false,
    });
  } catch {
    return String(expr || '');
  }
}

/**
 * Renders inline Markdown + LaTeX math:
 *   - inline code: `...`
 *   - display math inline: $$...$$ or \[...\]
 *   - inline math: $...$ or \(...\)
 *   - bold: **...**
 *   - italic: *...*
 */
export function renderInlineRichText(segment, keyPrefix, { dark = false } = {}) {
  if (!segment) return null;
  const codeCls = dark
    ? 'font-mono text-[12px] px-1.5 py-0.5 rounded-[3px] bg-[#1a2433] text-[#bae6fd]'
    : 'font-mono text-[12.5px] px-1.5 py-0.5 rounded-[3px] bg-[#ebe6da] text-[#171614]';
  const strongCls = dark ? 'font-semibold text-[#ffffff]' : 'font-semibold text-[#171614]';

  // Tokenize in priority order: code -> $$...$$ -> \[...\] -> \(...\) -> $...$ -> **...** -> *...*
  const tokenRegex =
    /(`[^`]+`|\$\$[\s\S]+?\$\$|\\\[[\s\S]+?\\\]|\\\([\s\S]+?\\\)|\$(?!\s)(?:[^$\\]|\\.)+?(?<!\s)\$|\*\*[^*]+\*\*|\*(?!\s)[^*]+?(?<!\s)\*)/g;

  const tokens = String(segment).split(tokenRegex);
  return tokens.map((tok, i) => {
    if (!tok) return null;

    if (tok.startsWith('`') && tok.endsWith('`') && tok.length >= 2) {
      return (
        <code key={`${keyPrefix}-c-${i}`} className={codeCls}>
          {tok.slice(1, -1)}
        </code>
      );
    }

    if (
      (tok.startsWith('$$') && tok.endsWith('$$') && tok.length >= 4) ||
      (tok.startsWith('\\[') && tok.endsWith('\\]') && tok.length >= 4)
    ) {
      const expr = tok.slice(2, -2);
      return (
        <span
          key={`${keyPrefix}-dm-${i}`}
          className="block my-2 overflow-x-auto text-center"
          dangerouslySetInnerHTML={{ __html: renderKatexHtml(expr, true) }}
        />
      );
    }

    if (tok.startsWith('\\(') && tok.endsWith('\\)') && tok.length >= 4) {
      const expr = tok.slice(2, -2);
      return (
        <span
          key={`${keyPrefix}-im1-${i}`}
          className="inline-block align-baseline mx-0.5"
          dangerouslySetInnerHTML={{ __html: renderKatexHtml(expr, false) }}
        />
      );
    }

    if (tok.startsWith('$') && tok.endsWith('$') && tok.length >= 3) {
      const expr = tok.slice(1, -1);
      return (
        <span
          key={`${keyPrefix}-im2-${i}`}
          className="inline-block align-baseline mx-0.5"
          dangerouslySetInnerHTML={{ __html: renderKatexHtml(expr, false) }}
        />
      );
    }

    if (tok.startsWith('**') && tok.endsWith('**') && tok.length >= 4) {
      return (
        <strong key={`${keyPrefix}-b-${i}`} className={strongCls}>
          {renderInlineRichText(tok.slice(2, -2), `${keyPrefix}-bi-${i}`, { dark })}
        </strong>
      );
    }

    if (tok.startsWith('*') && tok.endsWith('*') && tok.length >= 3) {
      return (
        <em key={`${keyPrefix}-em-${i}`} className="italic">
          {tok.slice(1, -1)}
        </em>
      );
    }

    // Standard Markdown backslash unescaping for plain text segments (never runs inside code or LaTeX!)
    const unescaped = tok.replace(/\\([.\\_\-*#[\]()+>!|{}~`])/g, '$1');
    return <React.Fragment key={`${keyPrefix}-t-${i}`}>{unescaped}</React.Fragment>;
  });
}

export function MathDisplayBlock({ expr, dark = false }) {
  return (
    <div
      className={`my-2.5 px-4 py-3 rounded-[6px] overflow-x-auto text-center ${
        dark
          ? 'bg-[#101620] border border-[#223044] text-[#f3f6fa]'
          : 'bg-[#f3f0e8] border border-[#e2dccf] text-[#161615]'
      }`}
      dangerouslySetInnerHTML={{ __html: renderKatexHtml(expr, true) }}
    />
  );
}

function isTableSeparatorLine(line) {
  const t = line.trim();
  if (!t.includes('|') || !t.includes('-')) return false;
  const cleaned = t.replace(/^\||\|$/g, '');
  const cells = cleaned.split('|').map((c) => c.trim());
  return cells.length >= 2 && cells.every((c) => /^:?-{2,}:?$/.test(c));
}

function splitTableRow(line) {
  const cleaned = line.trim().replace(/^\||\|$/g, '');
  return cleaned.split('|').map((c) => c.trim());
}

/**
 * Group lines into structured Markdown + LaTeX blocks:
 *   - 'math'  ($$ ... $$ or \[ ... \])
 *   - 'code'  (```lang ... ```)
 *   - 'table' (Markdown pipe table)
 *   - 'line'  (single line for headings, port specs, lists, paragraphs)
 */
export function parseMarkdownBlocks(lines = []) {
  const blocks = [];
  let i = 0;

  while (i < lines.length) {
    const raw = lines[i];
    const trimmed = raw.trim();

    // 1. Fenced code block
    if (trimmed.startsWith('```')) {
      const lang = trimmed.slice(3).trim();
      const codeLines = [];
      const rawLines = [raw];
      i++;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        codeLines.push(lines[i]);
        rawLines.push(lines[i]);
        i++;
      }
      if (i < lines.length) {
        rawLines.push(lines[i]);
        i++;
      }
      blocks.push({ type: 'code', lang, code: codeLines.join('\n'), rawLines });
      continue;
    }

    // 2. Display math block: $$...$$ or \[...\]
    if (trimmed === '$$' || (trimmed.startsWith('$$') && !trimmed.slice(2).includes('$$'))) {
      const exprLines = [];
      const rawLines = [raw];
      const firstRest = trimmed.slice(2).trim();
      if (firstRest) exprLines.push(firstRest);
      i++;
      while (i < lines.length) {
        const cur = lines[i];
        const ct = cur.trim();
        rawLines.push(cur);
        if (ct.endsWith('$$')) {
          const before = ct.slice(0, -2).trim();
          if (before) exprLines.push(before);
          i++;
          break;
        }
        exprLines.push(cur);
        i++;
      }
      blocks.push({ type: 'math', expr: exprLines.join('\n'), rawLines });
      continue;
    }

    if (trimmed.startsWith('$$') && trimmed.endsWith('$$') && trimmed.length > 4) {
      blocks.push({ type: 'math', expr: trimmed.slice(2, -2).trim(), rawLines: [raw] });
      i++;
      continue;
    }

    if (trimmed === '\\[' || (trimmed.startsWith('\\[') && !trimmed.includes('\\]'))) {
      const exprLines = [];
      const rawLines = [raw];
      const firstRest = trimmed.slice(2).trim();
      if (firstRest) exprLines.push(firstRest);
      i++;
      while (i < lines.length) {
        const cur = lines[i];
        const ct = cur.trim();
        rawLines.push(cur);
        if (ct.endsWith('\\]')) {
          const before = ct.slice(0, -2).trim();
          if (before) exprLines.push(before);
          i++;
          break;
        }
        exprLines.push(cur);
        i++;
      }
      blocks.push({ type: 'math', expr: exprLines.join('\n'), rawLines });
      continue;
    }

    if (trimmed.startsWith('\\[') && trimmed.endsWith('\\]') && trimmed.length > 4) {
      blocks.push({ type: 'math', expr: trimmed.slice(2, -2).trim(), rawLines: [raw] });
      i++;
      continue;
    }

    // 3. Markdown pipe table
    if (
      trimmed.includes('|') &&
      i + 1 < lines.length &&
      isTableSeparatorLine(lines[i + 1])
    ) {
      const headers = splitTableRow(raw);
      const rawLines = [raw, lines[i + 1]];
      const rows = [];
      i += 2;
      while (i < lines.length && lines[i].trim().includes('|') && !lines[i].trim().startsWith('#')) {
        rows.push(splitTableRow(lines[i]));
        rawLines.push(lines[i]);
        i++;
      }
      blocks.push({ type: 'table', headers, rows, rawLines });
      continue;
    }

    // 4. Standalone Markdown image: ![alt](url)
    const imgM = trimmed.match(/^!\[([^\]]*)\]\(([^)\s]+)\)$/);
    if (imgM) {
      blocks.push({ type: 'image', alt: imgM[1] || '文档配图', src: imgM[2], rawLines: [raw] });
      i++;
      continue;
    }

    blocks.push({ type: 'line', raw });
    i++;
  }

  return blocks;
}

/**
 * Full-featured Markdown + LaTeX preview renderer (used in New Spec Import Modal).
 */
export function MarkdownLatexPreview({ text = '', dark = true }) {
  if (!text.trim()) {
    return (
      <div className="py-10 text-center text-[12.5px] text-[#64748b]">
        暂无内容可预览，请上传文档或切换到「编辑源码」粘贴 Spec（支持 Markdown 表格与 LaTeX 公式 `$...$` / `$$...$$`）。
      </div>
    );
  }

  const blocks = parseMarkdownBlocks(text.split(/\r?\n/));

  return (
    <div className={`space-y-2.5 text-[13.5px] leading-relaxed ${dark ? 'text-[#dbe4ee]' : 'text-[#22201c]'}`}>
      {blocks.map((blk, bIdx) => {
        if (blk.type === 'math') {
          return <MathDisplayBlock key={`m-${bIdx}`} expr={blk.expr} dark={dark} />;
        }

        if (blk.type === 'code') {
          return (
            <pre
              key={`c-${bIdx}`}
              className={`p-3 rounded-[6px] font-mono text-[12px] leading-5 overflow-x-auto ${
                dark
                  ? 'bg-[#080b10] border border-[#1f2b3a] text-[#cde3f8]'
                  : 'bg-[#efece4] border border-[#dcd5c7] text-[#1c1b18]'
              }`}
            >
              {blk.code}
            </pre>
          );
        }

        if (blk.type === 'table') {
          return (
            <div
              key={`tb-${bIdx}`}
              className={`overflow-x-auto rounded-[6px] border ${
                dark ? 'border-[#233042]' : 'border-[#dbd4c5]'
              }`}
            >
              <table className="w-full text-left border-collapse text-[12.5px]">
                <thead className={dark ? 'bg-[#141c27] text-[#e2e8f0]' : 'bg-[#eeeae0] text-[#171614]'}>
                  <tr>
                    {blk.headers.map((h, hIdx) => (
                      <th
                        key={hIdx}
                        className={`px-3 py-1.5 font-semibold border-b ${
                          dark ? 'border-[#233042]' : 'border-[#dbd4c5]'
                        }`}
                      >
                        {renderInlineRichText(h, `th-${bIdx}-${hIdx}`, { dark })}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody className={dark ? 'divide-y divide-[#1b2432]' : 'divide-y divide-[#e8e2d5]'}>
                  {blk.rows.map((row, rIdx) => (
                    <tr key={rIdx} className={dark ? 'hover:bg-[#121923]' : 'hover:bg-[#f4f1ea]'}>
                      {blk.headers.map((_, cIdx) => (
                        <td key={cIdx} className="px-3 py-1.5 align-top">
                          {renderInlineRichText(row[cIdx] || '', `td-${bIdx}-${rIdx}-${cIdx}`, { dark })}
                        </td>
                      ))}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          );
        }

        if (blk.type === 'image') {
          return (
            <figure
              key={`img-${bIdx}`}
              className={`my-3 rounded-[6px] border p-2.5 text-center ${
                dark ? 'border-[#253244] bg-[#0b1017]' : 'border-[#d6d0c2] bg-[#f5f3ec]'
              }`}
            >
              <img
                src={blk.src}
                alt={blk.alt}
                loading="lazy"
                className="max-h-[340px] max-w-full mx-auto rounded-[4px] bg-white object-contain"
              />
              {blk.alt && (
                <figcaption className={`mt-1.5 text-[11.5px] ${dark ? 'text-[#94a3b8]' : 'text-[#57534a]'}`}>
                  {blk.alt}
                </figcaption>
              )}
            </figure>
          );
        }

        const trimmed = blk.raw.trim();
        if (!trimmed) return <div key={`sp-${bIdx}`} className="h-1" />;

        if (trimmed.startsWith('# ')) {
          return (
            <h2
              key={`h1-${bIdx}`}
              className={`text-[18px] font-bold pb-2 border-b ${
                dark ? 'text-white border-[#243245]' : 'text-[#161615] border-[#161615]'
              }`}
            >
              {renderInlineRichText(trimmed.slice(2), `h1-${bIdx}`, { dark })}
            </h2>
          );
        }

        if (trimmed.startsWith('## ')) {
          return (
            <h3
              key={`h2-${bIdx}`}
              className={`text-[15.5px] font-semibold pt-2 pb-1 border-b ${
                dark ? 'text-[#f1f5f9] border-[#1f2a38]' : 'text-[#171614] border-[#e4dfd3]'
              }`}
            >
              {renderInlineRichText(trimmed.slice(3), `h2-${bIdx}`, { dark })}
            </h3>
          );
        }

        if (trimmed.startsWith('### ')) {
          return (
            <h4 key={`h3-${bIdx}`} className={`text-[14px] font-semibold pt-1.5 ${dark ? 'text-[#e2e8f0]' : 'text-[#171614]'}`}>
              {renderInlineRichText(trimmed.slice(4), `h3-${bIdx}`, { dark })}
            </h4>
          );
        }

        if (trimmed.startsWith('#### ')) {
          return (
            <h5 key={`h4-${bIdx}`} className={`text-[13px] font-semibold pt-1 ${dark ? 'text-[#cbd5e1]' : 'text-[#2c2a25]'}`}>
              {renderInlineRichText(trimmed.slice(5), `h4-${bIdx}`, { dark })}
            </h5>
          );
        }

        if (trimmed.startsWith('> ')) {
          return (
            <blockquote
              key={`bq-${bIdx}`}
              className={`pl-3 border-l-2 italic ${
                dark ? 'border-[#38bdf8] text-[#9fb2c7]' : 'border-[#9a7424] text-[#57534a]'
              }`}
            >
              {renderInlineRichText(trimmed.slice(2), `bq-${bIdx}`, { dark })}
            </blockquote>
          );
        }

        if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
          return (
            <div key={`ul-${bIdx}`} className="flex items-start gap-2 pl-1">
              <span className="mt-2 w-1.5 h-1.5 rounded-full bg-[#38bdf8] shrink-0" />
              <div className="flex-1 min-w-0">
                {renderInlineRichText(trimmed.slice(2), `ul-${bIdx}`, { dark })}
              </div>
            </div>
          );
        }

        const numMatch = trimmed.match(/^(\d+)\\?\.\s+(.*)$/);
        if (numMatch) {
          return (
            <div key={`ol-${bIdx}`} className="flex items-baseline gap-2.5">
              <span className="font-mono text-[12px] text-[#7dd3fc] shrink-0 w-5 text-right num">
                {numMatch[1]}.
              </span>
              <div className="flex-1 min-w-0">
                {renderInlineRichText(numMatch[2], `ol-${bIdx}`, { dark })}
              </div>
            </div>
          );
        }

        return (
          <p key={`p-${bIdx}`}>
            {renderInlineRichText(trimmed, `p-${bIdx}`, { dark })}
          </p>
        );
      })}
    </div>
  );
}
