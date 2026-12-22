import { mkdirSync, writeFileSync, existsSync } from 'node:fs';
import path from 'node:path';
import { randomUUID } from 'node:crypto';
import { PDFParse } from 'pdf-parse';
import mammoth from 'mammoth';

export const UPLOADS_ROOT = path.resolve(process.cwd(), 'sessions', '_uploads');
mkdirSync(UPLOADS_ROOT, { recursive: true });

const FIGURE_HINT_RE =
  /(?:如下图|如图所示|见图|图\s*\d|波形|时序图|框图|状态机|结构图|示意图|码型|Figure\s*\d|Fig\.\s*\d|waveform|timing diagram|block diagram|state machine)/i;

const CJK_CHAR_RE = /[\u4e00-\u9fff\u3000-\u303f\uff00-\uffef]/;

function isHeadingOrListLine(line = '') {
  const t = line.trim();
  if (!t) return true;
  if (/^#{1,6}\s+/.test(t)) return true;
  if (/^[一二三四五六七八九十百]+[、.．]\s*/.test(t)) return true;
  if (/^[（(][一二三四五六七八九十\d]+[）)]\s*/.test(t)) return true;
  if (/^(?:[IVX]+|[a-zA-Z])[、.．]\s+/.test(t)) return true;
  if (/^\d+(?:\.\d+)*[、.．]\s*\S/.test(t)) return true;
  if (/^[-*+•▪]\s+/.test(t)) return true;
  if (/^\|.+\|$/.test(t)) return true;
  if (/^!\[.*\]\(.*\)$/.test(t)) return true;
  // Hardware signal/port line like `Clk：...`, `D_en: ...`, `SOF 为...`
  if (/^[A-Za-z][A-Za-z0-9_[\]:]{0,18}\s*[：:]\s*\S/.test(t)) return true;
  if (/^(?:Project|Module|Title|Spec)\s*[：:]/i.test(t)) return true;
  return false;
}

function endsWithHardBreak(line = '') {
  const t = line.trim();
  if (!t) return true;
  if (/[。！？；.!?;：:]$/.test(t)) return true;
  if (t.length <= 26 && isHeadingOrListLine(t)) return true;
  return false;
}

function cleanPdfLineSpaces(rawLine = '') {
  // pdf-parse often inserts `\t` between every CJK/ASCII token; normalize cleanly!
  let s = rawLine.replace(/\u00a0/g, ' ').replace(/\t+/g, ' ').replace(/ {2,}/g, ' ').trim();
  // Remove redundant space between two CJK characters (e.g. "修正 编码" -> "修正编码")
  s = s.replace(/([\u4e00-\u9fff])\s+([\u4e00-\u9fff])/g, '$1$2');
  // Remove redundant space before CJK punctuation
  s = s.replace(/\s+([，。、；：！？）》】」』])/g, '$1');
  s = s.replace(/([（《【「『])\s+/g, '$1');
  return s;
}

function smartJoinLines(lines) {
  const out = [];
  for (const raw of lines) {
    const line = cleanPdfLineSpaces(raw);
    if (!line) {
      if (out.length > 0 && out[out.length - 1] !== '') out.push('');
      continue;
    }
    if (out.length === 0 || out[out.length - 1] === '') {
      out.push(line);
      continue;
    }
    const prev = out[out.length - 1];
    // Keep separate if previous line ends a sentence/heading/port OR current line starts a heading/list/port
    if (endsWithHardBreak(prev) || isHeadingOrListLine(prev) || isHeadingOrListLine(line)) {
      out.push(line);
      continue;
    }
    // Rejoin soft-wrapped line cleanly (no extra space between two CJK chars!)
    const prevLast = prev[prev.length - 1];
    const currFirst = line[0];
    const joiner = CJK_CHAR_RE.test(prevLast) && CJK_CHAR_RE.test(currFirst) ? '' : ' ';
    out[out.length - 1] = prev + joiner + line;
  }
  return out;
}

function promoteMarkdownStructure(lines, fallbackTitle = '') {
  const result = [];
  let hasH1 = false;

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (!line) {
      result.push('');
      continue;
    }
    if (/^#{1,6}\s+/.test(line) || /^!\[/.test(line) || /^\|/.test(line)) {
      if (line.startsWith('# ')) hasH1 = true;
      result.push(line);
      continue;
    }

    // Top-level project / spec title line
    if (!hasH1 && i <= 2 && /^(?:Project|Spec|Module)\s*[：:]/i.test(line)) {
      hasH1 = true;
      result.push(`# ${line}`);
      continue;
    }

    // Chinese major sections: 一、实验目标 -> ## 一、实验目标
    if (/^[一二三四五六七八九十]+[、.．]\s*\S/.test(line) && line.length <= 45) {
      result.push(`## ${line}`);
      continue;
    }

    // Numbered subsections when short (e.g. "2、编码器", "1.2 接口定义")
    if (/^\d+\.\d+(?:\.\d+)?\s+\S/.test(line) && line.length <= 50) {
      result.push(`### ${line}`);
      continue;
    }
    if (/^\d+[、]\s*\S/.test(line) && line.length <= 28 && !/[。；，,]/.test(line)) {
      result.push(`### ${line}`);
      continue;
    }

    // Roman subheaders: I、输入管脚： -> #### I、输入管脚
    if (/^[IVX]+[、.．]\s*\S/.test(line) && line.length <= 36) {
      result.push(`#### ${line.replace(/[：:]$/, '')}`);
      continue;
    }

    // Port / Signal definition lines: `Clk：时钟周期 0.2 μs` -> `- `Clk`：时钟周期 0.2 μs`
    const portM = line.match(/^([A-Za-z][A-Za-z0-9_[\]:]{0,18})\s*[：:]\s*(.+)$/);
    if (portM && !/^(?:http|https|Project|Note|Example|Fig|Figure)$/i.test(portM[1])) {
      result.push(`- \`${portM[1]}\`：${portM[2]}`);
      continue;
    }

    // Lettered sub-items: a. ... -> - **a.** ...
    const letterM = line.match(/^([a-zA-Z])[.．、]\s+(.+)$/);
    if (letterM) {
      result.push(`- **${letterM[1]}.** ${letterM[2]}`);
      continue;
    }

    result.push(line);
  }

  if (!hasH1 && fallbackTitle) {
    result.unshift(`# ${fallbackTitle}`, '');
  }
  return result.join('\n').replace(/\n{3,}/g, '\n\n').trim();
}

function formatTableAsMarkdown(rows = []) {
  if (!Array.isArray(rows) || rows.length < 2) return '';
  const cleaned = rows
    .map((r) => (Array.isArray(r) ? r.map((c) => cleanPdfLineSpaces(String(c ?? '')).replace(/\|/g, '\\|')) : []))
    .filter((r) => r.some((c) => c.length > 0));
  if (cleaned.length < 2) return '';
  const colCount = Math.max(...cleaned.map((r) => r.length));
  if (colCount < 2) return '';
  const norm = cleaned.map((r) => {
    const copy = [...r];
    while (copy.length < colCount) copy.push('');
    return copy;
  });
  const header = `| ${norm[0].join(' | ')} |`;
  const sep = `| ${norm[0].map(() => '---').join(' | ')} |`;
  const body = norm.slice(1).map((r) => `| ${r.join(' | ')} |`);
  return [header, sep, ...body].join('\n');
}

function saveAssetFile(uploadDir, uploadId, filename, buffer, meta = {}) {
  mkdirSync(uploadDir, { recursive: true });
  const absPath = path.join(uploadDir, filename);
  writeFileSync(absPath, buffer);
  return {
    id: filename.replace(/\.[^.]+$/, ''),
    filename,
    url: `/api/uploads/${uploadId}/${encodeURIComponent(filename)}`,
    absPath,
    mimeType: filename.endsWith('.jpg') || filename.endsWith('.jpeg') ? 'image/jpeg' : 'image/png',
    sizeBytes: buffer.length,
    ...meta,
  };
}

/**
 * Parse a PDF buffer into clean Markdown + extracted figure/page PNG assets + structured tables.
 */
export async function parsePdfSpecDocument(buffer, baseTitle = 'Spec') {
  const uploadId = `up-${randomUUID().slice(0, 10)}`;
  const uploadDir = path.join(UPLOADS_ROOT, uploadId);
  const assets = [];

  const parser = new PDFParse({ data: buffer });
  try {
    const textResult = await parser.getText();
    const rawPages = Array.isArray(textResult?.pages) ? textResult.pages : [];
    const totalPages = textResult?.total || rawPages.length || 1;

    // 1. Detect repeated running headers/footers across multi-page PDFs (e.g. "IC 设计与方法 2026-2027 秋")
    const firstLineCounts = new Map();
    const lastLineCounts = new Map();
    const perPageCleanLines = rawPages.map((pg) => {
      const ls = String(pg.text || '')
        .replace(/\r\n/g, '\n')
        .split('\n')
        .map(cleanPdfLineSpaces)
        .filter((l) => l && !/^--\s*\d+\s+of\s+\d+\s*--$/i.test(l) && !/^第\s*\d+\s*页(?:\s*共\s*\d+\s*页)?$/.test(l));
      if (ls.length > 0) {
        firstLineCounts.set(ls[0], (firstLineCounts.get(ls[0]) || 0) + 1);
        const last = ls[ls.length - 1];
        if (last.length <= 48) {
          lastLineCounts.set(last, (lastLineCounts.get(last) || 0) + 1);
        }
      }
      return ls;
    });

    const repeatedHeaders = new Set(
      totalPages >= 2
        ? [...firstLineCounts.entries()].filter(([, cnt]) => cnt >= 2).map(([line]) => line)
        : []
    );
    const repeatedFooters = new Set(
      totalPages >= 2
        ? [...lastLineCounts.entries()].filter(([, cnt]) => cnt >= 2).map(([line]) => line)
        : []
    );

    // 2. Extract embedded raster images (waveforms, block diagrams, state diagrams)
    let embeddedByPage = new Map();
    try {
      const imgRes = await parser.getImage({ imageBuffer: true, imageDataUrl: false, imageThreshold: 48 });
      for (const pg of imgRes?.pages || []) {
        const list = [];
        let idx = 0;
        for (const img of pg.images || []) {
          if (!img?.data || img.data.length < 512) continue;
          if ((img.width && img.width < 48) || (img.height && img.height < 48)) continue;
          idx++;
          const fname = `page_${pg.pageNumber}_fig_${idx}.png`;
          const asset = saveAssetFile(uploadDir, uploadId, fname, Buffer.from(img.data), {
            page: pg.pageNumber,
            kind: 'embedded_figure',
            label: `第 ${pg.pageNumber} 页配图 ${idx}`,
            width: img.width || null,
            height: img.height || null,
          });
          assets.push(asset);
          list.push(asset);
        }
        if (list.length > 0) embeddedByPage.set(pg.pageNumber, list);
      }
    } catch {
      // ignore embedded image extraction errors and rely on page screenshots
    }

    // 3. Render full-page PNGs for pages that mention figures/waveforms without embedded bitmaps
    //    (captures vector drawings, Word/Visio shapes, TikZ timing diagrams, and scanned pages!)
    const pagesNeedingRender = [];
    for (let i = 0; i < rawPages.length; i++) {
      const pageNum = rawPages[i].num || i + 1;
      const pageText = String(rawPages[i].text || '');
      const hasEmbedded = (embeddedByPage.get(pageNum) || []).length > 0;
      const mentionsFigure = FIGURE_HINT_RE.test(pageText);
      const isScannedOrSparse = pageText.trim().length < 80;
      if ((mentionsFigure && !hasEmbedded) || isScannedOrSparse) {
        pagesNeedingRender.push(pageNum);
      }
    }
    // Always cap rendered pages at 12 so large PDFs stay fast
    const renderTargets = pagesNeedingRender.slice(0, 12);
    const renderedByPage = new Map();
    if (renderTargets.length > 0) {
      try {
        const shotRes = await parser.getScreenshot({
          partial: renderTargets,
          scale: 1.5,
          imageBuffer: true,
          imageDataUrl: false,
        });
        for (const pg of shotRes?.pages || []) {
          if (!pg?.data || pg.data.length < 512) continue;
          const fname = `page_${pg.pageNumber}_render.png`;
          const asset = saveAssetFile(uploadDir, uploadId, fname, Buffer.from(pg.data), {
            page: pg.pageNumber,
            kind: 'page_render',
            label: `第 ${pg.pageNumber} 页完整渲染图（含矢量波形/配图）`,
            width: pg.width || null,
            height: pg.height || null,
          });
          assets.push(asset);
          renderedByPage.set(pg.pageNumber, asset);
        }
      } catch {
        // ignore screenshot errors
      }
    }

    // 4. Extract structured tables if present
    const tablesByPage = new Map();
    try {
      const tblRes = await parser.getTable();
      for (const pg of tblRes?.pages || []) {
        const mds = (pg.tables || []).map(formatTableAsMarkdown).filter(Boolean);
        if (mds.length > 0) tablesByPage.set(pg.num, mds);
      }
    } catch {
      // ignore table errors
    }

    // 5. Assemble clean Markdown with inline figure embeds right after each page's prose!
    const assembledLines = [];
    for (let i = 0; i < perPageCleanLines.length; i++) {
      const pageNum = rawPages[i]?.num || i + 1;
      let lines = [...perPageCleanLines[i]];
      if (lines.length > 0 && repeatedHeaders.has(lines[0])) lines.shift();
      if (lines.length > 0 && repeatedFooters.has(lines[lines.length - 1])) lines.pop();

      const joined = smartJoinLines(lines);
      assembledLines.push(...joined);

      const pageFigs = embeddedByPage.get(pageNum) || [];
      for (const fig of pageFigs) {
        assembledLines.push('', `![${fig.label}](${fig.url})`, '');
      }
      const pageRender = renderedByPage.get(pageNum);
      if (pageRender) {
        assembledLines.push('', `![${pageRender.label}](${pageRender.url})`, '');
      }
      const pageTables = tablesByPage.get(pageNum) || [];
      for (const tblMd of pageTables) {
        // Only append extracted table if text doesn't already look pipe-formatted
        assembledLines.push('', tblMd, '');
      }
    }

    const finalMarkdown = promoteMarkdownStructure(assembledLines, baseTitle);
    const hasUsableContent = finalMarkdown.replace(/!\[[^\]]*\]\([^)]*\)/g, '').trim().length > 0 || assets.length > 0;

    return {
      ok: hasUsableContent,
      uploadId,
      title: baseTitle,
      text: finalMarkdown,
      assets,
      meta: {
        ext: '.pdf',
        pages: totalPages,
        chars: finalMarkdown.length,
        imageCount: assets.length,
        embeddedImageCount: assets.filter((a) => a.kind === 'embedded_figure').length,
        renderedPageCount: assets.filter((a) => a.kind === 'page_render').length,
      },
    };
  } finally {
    await parser.destroy().catch(() => {});
  }
}

/**
 * Parse a DOCX buffer into clean Markdown + extracted embedded images.
 */
export async function parseDocxSpecDocument(buffer, baseTitle = 'Spec') {
  const uploadId = `up-${randomUUID().slice(0, 10)}`;
  const uploadDir = path.join(UPLOADS_ROOT, uploadId);
  const assets = [];
  let imgIdx = 0;

  let text = '';
  try {
    const md = await mammoth.convertToMarkdown(
      { buffer },
      {
        convertImage: mammoth.images.imgElement(async (image) => {
          imgIdx++;
          const imgBuf = await image.read();
          const ext = (image.contentType || '').includes('jpeg') ? 'jpg' : 'png';
          const fname = `docx_fig_${imgIdx}.${ext}`;
          const asset = saveAssetFile(uploadDir, uploadId, fname, imgBuf, {
            page: null,
            kind: 'embedded_figure',
            label: `文档配图 ${imgIdx}`,
          });
          assets.push(asset);
          return { src: asset.url, alt: asset.label };
        }),
      }
    );
    text = (md?.value || '').trim();
  } catch {
    // fallback to raw text
  }

  if (!text) {
    const raw = await mammoth.extractRawText({ buffer });
    text = (raw?.value || '').trim();
  }

  const cleanedDocx = text
    .replace(/\r\n/g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .replace(/\\([._\-#>+!|])/g, '$1')
    .trim();

  return {
    ok: Boolean(cleanedDocx || assets.length > 0),
    uploadId,
    title: baseTitle,
    text: cleanedDocx,
    assets,
    meta: {
      ext: '.docx',
      pages: null,
      chars: cleanedDocx.length,
      imageCount: assets.length,
    },
  };
}

export function resolveUploadAssetPath(uploadId, filename) {
  if (!/^[a-zA-Z0-9_-]+$/.test(uploadId)) return null;
  const safeFile = path.basename(filename || '');
  if (!safeFile || safeFile !== filename) return null;
  const abs = path.join(UPLOADS_ROOT, uploadId, safeFile);
  if (!existsSync(abs)) return null;
  return abs;
}
