/**
 * Utilities for hover-synced Spec Clause <-> Partial.lean block highlighting.
 * Works across both curated demos and freshly generated Agent/LLM Partial.lean files.
 */

const LEAN_STOPWORDS = new Set([
  'option', 'bool', 'nat', 'int', 'string', 'list', 'unit', 'true', 'false',
  'none', 'some', 'def', 'inductive', 'structure', 'where', 'deriving',
  'decidableeq', 'repr', 'beq', 'if', 'then', 'else', 'match', 'with',
  'fun', 'let', 'in', 'by', 'decide', 'theorem', 'lemma', 'import', 'open',
  'and', 'or', 'not', 'when', 'the', 'for', 'all', 'into', 'from', 'high', 'low',
]);

const GENERIC_CONTAINERS = new Set([
  'admits', 'ctx', 'obs', 'cfg', 'case', 'properties', 'defaultcfg', 'legal', 'ctxcost',
]);

function normalizeText(s = '') {
  return String(s)
    .replace(/[`*_]/g, '')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase();
}

function extractBacktickSignals(line = '') {
  const out = [];
  for (const m of String(line).matchAll(/`([^`]+)`/g)) {
    const raw = m[1].trim();
    // e.g. wr_data[31:0] -> wr_data
    const base = raw.replace(/\[[^\]]+\]/g, '').trim();
    for (const tok of base.split(/[^A-Za-z0-9_]+/)) {
      if (tok.length >= 2 && !LEAN_STOPWORDS.has(tok.toLowerCase())) {
        out.push(tok);
      }
    }
  }
  return Array.from(new Set(out));
}

/**
 * Given a raw Markdown Spec line, find the best matching clauseMap entry (or issue / signal fallback).
 */
export function matchSpecLineToClause(rawLine, clauseMap = [], issues = []) {
  const trimmed = (rawLine || '').trim();
  if (!trimmed || trimmed.startsWith('#')) return null;

  const normLine = normalizeText(trimmed);
  if (normLine.length < 3) return null;

  // 1. Direct or fuzzy match against clauseMap
  let bestClause = null;
  let bestScore = 0;

  for (const cl of clauseMap || []) {
    const rawEx = (cl.excerpt || '').trim();
    if (!rawEx) continue;
    const normEx = normalizeText(rawEx);
    if (!normEx) continue;

    let score = 0;
    if (trimmed.includes(rawEx)) {
      score = 100 + rawEx.length;
    } else if (normLine.includes(normEx) && normEx.length >= 4) {
      score = 80 + normEx.length;
    } else if (normEx.includes(normLine) && normLine.length >= 8) {
      score = 60 + normLine.length;
    }
    if (score > bestScore) {
      bestScore = score;
      bestClause = cl;
    }
  }

  if (bestClause) {
    return {
      ...bestClause,
      signals: extractBacktickSignals(trimmed),
    };
  }

  // 2. Match against diagnosed issues if clauseMap didn't cover the line verbatim
  for (const iss of issues || []) {
    const rawEx = (iss.specExcerpt || '').trim();
    if (rawEx && (trimmed.includes(rawEx) || normLine.includes(normalizeText(rawEx)))) {
      const sym = iss.choiceName
        ? `K${iss.choiceName} / c_${iss.choiceName}`
        : iss.holeName
          ? `h_${iss.holeName} / cfgPin_${iss.holeName}`
          : '';
      return {
        id: iss.id,
        excerpt: rawEx,
        kind: iss.type === 'incompleteness' ? 'hole' : 'choice',
        leanSymbol: sym,
        note: iss.title,
        signals: extractBacktickSignals(trimmed),
      };
    }
  }

  // 3. Port / signal line fallback (e.g. `- `wr_en`: Write enable` or inline identifiers like `base`, `stride`, `EP_CM`)
  const signals = extractBacktickSignals(trimmed);
  if (signals.length > 0) {
    return {
      id: signals[0],
      excerpt: trimmed.replace(/^[-*\d.]+\s*/, ''),
      kind: 'signal',
      leanSymbol: signals.join(' / '),
      note: `信号 / 标识符：${signals.join(', ')}`,
      signals,
    };
  }

  // 4. Plain English / LaTeX / hardware identifier fallback (for live Partial.lean before clauseMap finishes!)
  const rawTokens = [];
  for (const m of trimmed.matchAll(/\b([A-Za-z][A-Za-z0-9_]{1,24})\b/g)) {
    const tok = m[1];
    if (!LEAN_STOPWORDS.has(tok.toLowerCase()) && !/^(spec|bit|bits|byte|bytes|cycle|cycles|mod|times|cdot|text|mathrm|le|ge|ne)$/i.test(tok)) {
      rawTokens.push(tok);
    }
  }
  const uniq = Array.from(new Set(rawTokens)).slice(0, 6);
  if (uniq.length > 0) {
    return {
      id: uniq[0],
      excerpt: trimmed.replace(/^[-*\d.]+\s*/, ''),
      kind: 'signal',
      leanSymbol: uniq.join(' / '),
      note: `关键词：${uniq.join(', ')}`,
      signals: uniq,
    };
  }

  return null;
}

function escapeRegExp(str) {
  return str.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function expandSymbolAliases(rawLeanSymbol = '') {
  const tokens = [];
  for (const part of String(rawLeanSymbol).split(/[^A-Za-z0-9_]+/)) {
    const t = part.trim();
    if (!t || t.length < 2) continue;
    if (LEAN_STOPWORDS.has(t.toLowerCase())) continue;
    tokens.push(t);
    // Cross-link K<name> <-> c_<name> and h_<name> <-> cfgPin_<name>
    if (/^K[a-z][A-Za-z0-9_]*$/.test(t)) {
      tokens.push(`c_${t.slice(1)}`);
    } else if (/^c_[A-Za-z0-9_]+$/.test(t)) {
      tokens.push(`K${t.slice(2)}`);
    } else if (/^h_[A-Za-z0-9_]+$/.test(t)) {
      const base = t.slice(2);
      tokens.push(`cfgPin_${base}`, `cfgPins_${base}`);
    } else if (/^cfgPin_[A-Za-z0-9_]+$/.test(t)) {
      tokens.push(`h_${t.slice(7)}`);
    }
  }
  return Array.from(new Set(tokens));
}

function expandBlockRange(lines, startIdx) {
  const result = [startIdx];
  const line = lines[startIdx] || '';
  const trimmed = line.trim();
  const baseIndent = line.search(/\S|$/);

  // Top-level declaration: inductive / structure / def / theorem
  if (/^(inductive|structure|def|theorem)\s+/.test(trimmed) && baseIndent === 0) {
    // Expand across contiguous indented body lines (stopping before next blank line or next top-level decl)
    for (let i = startIdx + 1; i < lines.length && i <= startIdx + 24; i++) {
      const next = lines[i];
      const nt = next.trim();
      if (!nt) break;
      const nextIndent = next.search(/\S|$/);
      if (nextIndent === 0 && !/^(where|\||deriving|\}|\])/.test(nt)) break;
      result.push(i);
    }
    return result;
  }

  // Property record item: `{ name := "prop_..."` or `, { name := "prop_..."`
  if (/name\s*:=\s*"/.test(trimmed)) {
    for (let i = startIdx + 1; i < lines.length && i <= startIdx + 8; i++) {
      const nt = lines[i].trim();
      result.push(i);
      if (nt.includes('}')) break;
    }
    return result;
  }

  // Indented `match ... with` or `if ... then` inside admits
  if (/^(?:let\s+\w+\s*:=\s*)?(?:match\b|if\b)/.test(trimmed)) {
    for (let i = startIdx + 1; i < lines.length && i <= startIdx + 12; i++) {
      const next = lines[i];
      const nt = next.trim();
      if (!nt) break;
      const nextIndent = next.search(/\S|$/);
      if (nextIndent <= baseIndent && !/^(?:\||else\b)/.test(nt)) break;
      result.push(i);
    }
    return result;
  }

  return result;
}

/**
 * Find all 1-based line numbers in `leanCode` that correspond to `hoveredClause`.
 */
export function findHighlightedLeanLines(leanCode = '', hoveredClause = null) {
  if (!leanCode || !hoveredClause) {
    return { lineSet: new Set(), firstLine: null, matchedSymbols: [] };
  }

  const lines = leanCode.split(/\r?\n/);
  const allTokens = expandSymbolAliases(hoveredClause.leanSymbol || '');
  const specificTokens = allTokens.filter((t) => !GENERIC_CONTAINERS.has(t.toLowerCase()));
  const signalTokens = (hoveredClause.signals || []).filter(
    (t) => t.length >= 2 && !LEAN_STOPWORDS.has(t.toLowerCase())
  );

  // Build search groups in priority order
  const searchList =
    specificTokens.length > 0
      ? specificTokens
      : signalTokens.length > 0
        ? signalTokens
        : allTokens;

  const lineSet = new Set();
  const matchedSymbols = new Set();

  const runSearch = (tokens) => {
    const regexes = tokens.map((t) => ({
      token: t,
      re: new RegExp(`(?<![A-Za-z0-9_])${escapeRegExp(t)}(?![A-Za-z0-9_])`),
    }));

    lines.forEach((line, idx) => {
      const trimmed = line.trim();
      // Skip pure comment-only lines unless a symbol is declared right beneath
      if (!trimmed || trimmed.startsWith('--') || trimmed.startsWith('/-')) return;

      for (const { token, re } of regexes) {
        if (re.test(line)) {
          matchedSymbols.add(token);
          const block = expandBlockRange(lines, idx);
          block.forEach((bIdx) => lineSet.add(bIdx + 1)); // 1-based line numbers
          break;
        }
      }
    });
  };

  runSearch(searchList);

  // Fallback: if specificTokens found nothing (e.g. viewing UnifiedLeanSpec or ConsistencyProof), try signalTokens!
  if (lineSet.size === 0 && signalTokens.length > 0 && searchList !== signalTokens) {
    runSearch(signalTokens);
  }

  // Second fallback: camelCase/snake_case fuzzy match (e.g. `rd_data` -> `rdData`, `wr_en` -> `wrEn`, `rst_n` -> `rst`)
  if (lineSet.size === 0 && signalTokens.length > 0) {
    const camelVariants = signalTokens
      .map((s) => s.replace(/_([a-zA-Z0-9])/g, (_, ch) => ch.toUpperCase()))
      .filter((s) => !signalTokens.includes(s));
    if (camelVariants.length > 0) {
      runSearch(camelVariants);
    }
  }

  const sorted = Array.from(lineSet).sort((a, b) => a - b);
  return {
    lineSet,
    firstLine: sorted.length > 0 ? sorted[0] : null,
    matchedSymbols: Array.from(matchedSymbols),
  };
}

/**
 * Detect lines that are purely informational, out-of-scope, or implicitly represented by
 * cycle-level Lean semantics (e.g., system clock `clk` rising-edge rows) and therefore should
 * NOT be counted in the formalization coverage denominator.
 */
function isNonFormalizableSpecLine(trimmed = '', { isTableRow = false } = {}) {
  // 1. Scope / out-of-scope / overview / background / note / reference bullets
  if (
    /^[-*]\s+\*{0,2}(?:范围外|范围内|非本模块|不在范围|适用范围|背景|概述|目标|非目标|参考|备注|说明|约定|文档|Out of [Ss]cope|In [Ss]cope|Non-?goals?|Background|Overview|Scope|Note|References?)(?:\*{0,2})\s*[：:]/i.test(
      trimmed
    )
  ) {
    return true;
  }

  // 2. Pure prose list bullets mentioning out-of-scope / non-requirement disclaimers
  if (/^[-*]\s+.*(?:范围外|不包含|不负责|不在本模块|out of scope)/i.test(trimmed)) {
    return true;
  }

  // 3. Implicit system clock signal rows (cycle-level step semantics implicitly represent clock edges)
  if (isTableRow) {
    const cells = trimmed
      .replace(/^\|/, '')
      .replace(/\|$/, '')
      .split('|')
      .map((c) => c.trim().replace(/^`|`$/g, ''));
    const firstCell = (cells[0] || '').toLowerCase();
    const restText = cells.slice(1).join(' ');
    if (
      /^(?:clk|clock|sys_clk|pclk|aclk|hclk|i_clk|clk_i)$/.test(firstCell) &&
      /(?:时钟|上升沿|clock|rising|posedge)/i.test(restText)
    ) {
      return true;
    }
  } else {
    const portM = trimmed.match(/^[-*]\s+`([^`]+)`\s*:\s*(.*)$/);
    if (
      portM &&
      /^(?:clk|clock|sys_clk|pclk|aclk|hclk|i_clk|clk_i)$/i.test(portM[1].trim()) &&
      /(?:时钟|上升沿|clock|rising|posedge)/i.test(portM[2])
    ) {
      return true;
    }
  }

  return false;
}

/**
 * Determine whether a single Spec line (or table row) is already represented in `leanCode`
 * ('translated') or not yet covered ('untranslated'), or non-requirement prose ('neutral').
 */
export function evaluateSpecLineCoverage(rawLine, leanCode = '', clauseMap = [], issues = [], { isTableRow = false } = {}) {
  const trimmed = (rawLine || '').trim();
  if (!trimmed || trimmed.startsWith('#') || /^!\[.*\]\(.*\)$/.test(trimmed) || /^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) {
    return { status: 'neutral', clause: null, hitCount: 0, matchedSymbols: [] };
  }

  if (isNonFormalizableSpecLine(trimmed, { isTableRow })) {
    return { status: 'neutral', clause: null, hitCount: 0, matchedSymbols: [] };
  }

  const isSubstantive =
    isTableRow ||
    /^[-*]\s+/.test(trimmed) ||
    /^\d+\\?\.\s+/.test(trimmed) ||
    /`[^`]+`/.test(trimmed);

  const clause = matchSpecLineToClause(rawLine, clauseMap, issues);

  if (!leanCode || !leanCode.trim()) {
    return {
      status: isSubstantive ? 'untranslated' : 'neutral',
      clause,
      hitCount: 0,
      matchedSymbols: [],
    };
  }

  if (clause) {
    const hi = findHighlightedLeanLines(leanCode, clause);
    if (hi.lineSet.size > 0) {
      return {
        status: 'translated',
        clause,
        hitCount: hi.lineSet.size,
        matchedSymbols: hi.matchedSymbols,
      };
    }
  }

  // Fallback for parameter/constant table rows whose power-of-two equivalent value (e.g. `2^7 = 128`)
  // or bit-shift value is already used directly as a literal in `leanCode`
  if (isTableRow) {
    const powM = trimmed.match(/2\^\{?(\d+)\}?\s*=\s*(\d+)/);
    if (powM && new RegExp(`(?<![A-Za-z0-9_])${powM[2]}(?![A-Za-z0-9_])`).test(leanCode)) {
      return { status: 'translated', clause, hitCount: 1, matchedSymbols: [powM[2]] };
    }
  }

  return {
    status: isSubstantive ? 'untranslated' : 'neutral',
    clause,
    hitCount: 0,
    matchedSymbols: [],
  };
}

/**
 * Compute aggregate translation coverage stats across an entire Spec document against `leanCode`.
 */
export function computeSpecCoverageSummary(specText = '', leanCode = '', clauseMap = [], issues = []) {
  if (!specText) return { total: 0, translated: 0, untranslated: 0, pct: 0 };
  const lines = specText.split(/\r?\n/);
  let total = 0;
  let translated = 0;
  let inCode = false;
  let inMath = false;

  for (let i = 0; i < lines.length; i++) {
    const t = lines[i].trim();
    if (t.startsWith('```')) {
      inCode = !inCode;
      continue;
    }
    if (t === '$$' || t === '\\[' || t === '\\]') {
      inMath = !inMath;
      continue;
    }
    if (inCode || inMath || !t || t.startsWith('#')) continue;
    // Skip table separator lines like |---|---|
    if (t.includes('|') && /^\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?$/.test(t)) continue;
    // Skip table header line (line right before separator)
    if (
      t.includes('|') &&
      i + 1 < lines.length &&
      /^\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?$/.test(lines[i + 1].trim())
    ) {
      continue;
    }

    const isTableRow = t.includes('|');
    const cov = evaluateSpecLineCoverage(lines[i], leanCode, clauseMap, issues, { isTableRow });
    if (cov.status === 'neutral') continue;
    total++;
    if (cov.status === 'translated') translated++;
  }

  const untranslated = total - translated;
  const pct = total > 0 ? Math.round((translated / total) * 100) : 0;
  return { total, translated, untranslated, pct };
}

