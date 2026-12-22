import { execFile } from 'node:child_process';
import { existsSync, mkdirSync, statSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
export const LEAN_LIB_DIR = process.env.LEAN4DV_LEAN_LIB_DIR
  ? path.resolve(process.env.LEAN4DV_LEAN_LIB_DIR)
  : path.resolve(__dirname, '..', 'lean');
export const LEANSPEC_CORE_SRC = path.join(LEAN_LIB_DIR, 'LeanSpecCore.lean');
export const LEANSPEC_CORE_OLEAN = path.join(LEAN_LIB_DIR, 'LeanSpecCore.olean');

export function findLeanExecutable() {
  const candidates = [];
  if (process.env.LEAN_BIN) candidates.push(process.env.LEAN_BIN);

  const elanBin = path.join(
    homedir(),
    '.elan',
    'bin',
    process.platform === 'win32' ? 'lean.exe' : 'lean'
  );
  candidates.push(elanBin);
  candidates.push(process.platform === 'win32' ? 'lean.exe' : 'lean');

  for (const cand of candidates) {
    if (cand.includes(path.sep) && existsSync(cand)) {
      return cand;
    }
  }
  return 'lean';
}

let cachedLeanStatus = null;

export async function getLeanStatus({ forceRefresh = false } = {}) {
  if (cachedLeanStatus?.available && !forceRefresh) {
    return cachedLeanStatus;
  }
  const bin = findLeanExecutable();
  try {
    const { stdout } = await execFileAsync(bin, ['--version'], {
      timeout: 8000,
      windowsHide: true,
    });
    const firstLine = stdout.trim().split(/\r?\n/)[0] || '';
    const match = firstLine.match(/version\s+([^\s,]+)/i);
    cachedLeanStatus = {
      available: true,
      binary: bin,
      version: match ? match[1] : firstLine,
      raw: firstLine,
      coreLibraryReady: existsSync(LEANSPEC_CORE_OLEAN),
    };
    return cachedLeanStatus;
  } catch (err) {
    return {
      available: false,
      binary: bin,
      version: null,
      coreLibraryReady: false,
      error: err?.message || 'Lean 4 not found',
    };
  }
}

export async function ensureLeanSpecCore() {
  if (!existsSync(LEANSPEC_CORE_SRC)) return { ok: false, error: 'LeanSpecCore.lean missing' };
  const needsBuild =
    !existsSync(LEANSPEC_CORE_OLEAN) ||
    statSync(LEANSPEC_CORE_SRC).mtimeMs > statSync(LEANSPEC_CORE_OLEAN).mtimeMs;

  if (!needsBuild) {
    return { ok: true, cached: true, oleanPath: LEANSPEC_CORE_OLEAN };
  }

  const bin = findLeanExecutable();
  try {
    await execFileAsync(bin, ['-R', LEAN_LIB_DIR, '-o', LEANSPEC_CORE_OLEAN, LEANSPEC_CORE_SRC], {
      timeout: 60000,
      cwd: LEAN_LIB_DIR,
      windowsHide: true,
    });
    if (cachedLeanStatus) cachedLeanStatus.coreLibraryReady = true;
    return { ok: true, cached: false, oleanPath: LEANSPEC_CORE_OLEAN };
  } catch (err) {
    return { ok: false, error: err?.stderr || err?.message || 'Failed to build LeanSpecCore.olean' };
  }
}

export function parseLeanOutput(output, filePath) {
  const lines = (output || '').split(/\r?\n/);
  const diagnostics = [];
  const evalOutputs = [];
  const findings = [];
  const axioms = {};
  const sorryAxTheorems = [];
  let hasSorry = false;

  const baseName = filePath ? path.basename(filePath) : '';
  const diagRegex = /^.*?:(\d+):(\d+):\s*(error|warning|info):\s*(.*)$/i;
  const axiomDepRegex = /^'([^']+)'\s+depends on axioms:\s*\[([^\]]*)\]/;
  const axiomDepStartRegex = /^'([^']+)'\s+depends on axioms:\s*\[(.*)$/;
  const axiomNoneRegex = /^'([^']+)'\s+does not depend on any axioms/;

  let pendingAxiomThm = null;
  let pendingAxiomBuf = '';

  for (const rawLine of lines) {
    const line = rawLine.replace(/\r$/, '');
    if (!line.trim()) continue;

    // 0. Continuation of multi-line `#print axioms` list (common with bv_decide LRAT axioms)
    if (pendingAxiomThm) {
      pendingAxiomBuf += ' ' + line.trim();
      evalOutputs.push(line);
      const closeIdx = pendingAxiomBuf.indexOf(']');
      if (closeIdx !== -1) {
        const inner = pendingAxiomBuf.slice(0, closeIdx);
        const list = inner
          .split(',')
          .map((s) => s.trim())
          .filter(Boolean);
        axioms[pendingAxiomThm] = list;
        if (list.includes('sorryAx')) {
          hasSorry = true;
          sorryAxTheorems.push(pendingAxiomThm);
        }
        pendingAxiomThm = null;
        pendingAxiomBuf = '';
      }
      continue;
    }

    // 1. Official LEANSPEC:{...} JSON emitter lines
    if (line.startsWith('LEANSPEC:')) {
      try {
        findings.push(JSON.parse(line.slice('LEANSPEC:'.length)));
      } catch {
        evalOutputs.push(line);
      }
      continue;
    }

    // 2. #print axioms audit lines (official anti-sorryAx verification; supports single & multi-line)
    const depM = line.match(axiomDepRegex);
    if (depM) {
      const thm = depM[1];
      const list = depM[2]
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean);
      axioms[thm] = list;
      if (list.includes('sorryAx')) {
        hasSorry = true;
        sorryAxTheorems.push(thm);
      }
      evalOutputs.push(line);
      continue;
    }

    const depStartM = line.match(axiomDepStartRegex);
    if (depStartM) {
      pendingAxiomThm = depStartM[1];
      pendingAxiomBuf = depStartM[2];
      evalOutputs.push(line);
      continue;
    }

    const noneM = line.match(axiomNoneRegex);
    if (noneM) {
      axioms[noneM[1]] = [];
      evalOutputs.push(line);
      continue;
    }

    // 3. Lean compiler diagnostics
    const m = line.match(diagRegex);
    if (m) {
      const severity = m[3].toLowerCase();
      const message = m[4].trim();
      if (message.includes("uses 'sorry'") || message.includes('sorryAx')) {
        hasSorry = true;
      }
      diagnostics.push({
        line: Number(m[1]),
        col: Number(m[2]),
        severity,
        message,
        file: baseName,
      });
    } else if (
      diagnostics.length > 0 &&
      diagnostics[diagnostics.length - 1].severity !== 'info' &&
      (line.startsWith('  ') ||
        line.startsWith('\t') ||
        (/found a counterexample/i.test(diagnostics[diagnostics.length - 1].message) &&
          /^[^\s=]+\s*=\s*.+$/.test(line.trim())))
    ) {
      diagnostics[diagnostics.length - 1].message += '\n' + line;
    } else {
      evalOutputs.push(line);
    }
  }

  return { diagnostics, evalOutputs, findings, axioms, sorryAxTheorems, hasSorry };
}

export async function runLeanCode(
  code,
  targetFilePath,
  { timeoutMs = 45000, emitOlean = false, extraLeanPaths = [] } = {}
) {
  await ensureLeanSpecCore();
  const dir = path.dirname(targetFilePath);
  mkdirSync(dir, { recursive: true });
  writeFileSync(targetFilePath, code, 'utf8');

  const bin = findLeanExecutable();
  const started = Date.now();
  const oleanPath = targetFilePath.replace(/\.lean$/i, '.olean');
  const args = emitOlean
    ? ['-R', dir, '-o', oleanPath, targetFilePath]
    : ['-R', dir, targetFilePath];

  const sep = process.platform === 'win32' ? ';' : ':';
  const leanPathEntries = [dir, ...extraLeanPaths, LEAN_LIB_DIR];
  if (process.env.LEAN_PATH) leanPathEntries.push(process.env.LEAN_PATH);
  const env = { ...process.env, LEAN_PATH: leanPathEntries.join(sep) };

  try {
    const { stdout, stderr } = await execFileAsync(bin, args, {
      timeout: timeoutMs,
      maxBuffer: 8 * 1024 * 1024,
      cwd: dir,
      windowsHide: true,
      env,
    });
    const durationMs = Date.now() - started;
    const combined = [stdout, stderr].filter(Boolean).join('\n');
    const parsed = parseLeanOutput(combined, targetFilePath);
    const hasErrors = parsed.diagnostics.some((d) => d.severity === 'error');

    return {
      ok: !hasErrors,
      exitCode: 0,
      durationMs,
      filePath: targetFilePath,
      oleanPath: emitOlean ? oleanPath : null,
      stdout: stdout || '',
      stderr: stderr || '',
      evalOutput: parsed.evalOutputs.join('\n').trim(),
      diagnostics: parsed.diagnostics,
      findings: parsed.findings,
      axioms: parsed.axioms,
      sorryAxTheorems: parsed.sorryAxTheorems,
      hasSorry: parsed.hasSorry,
      checkedAt: new Date().toISOString(),
    };
  } catch (err) {
    const durationMs = Date.now() - started;
    const stdout = err?.stdout || '';
    const stderr = err?.stderr || err?.message || '';
    const combined = [stdout, stderr].filter(Boolean).join('\n');
    const parsed = parseLeanOutput(combined, targetFilePath);

    return {
      ok: false,
      exitCode: typeof err?.code === 'number' ? err.code : 1,
      durationMs,
      filePath: targetFilePath,
      oleanPath: null,
      stdout,
      stderr,
      evalOutput: parsed.evalOutputs.join('\n').trim(),
      diagnostics: parsed.diagnostics,
      findings: parsed.findings,
      axioms: parsed.axioms,
      sorryAxTheorems: parsed.sorryAxTheorems,
      hasSorry: parsed.hasSorry,
      checkedAt: new Date().toISOString(),
    };
  }
}

/* ============================================================================
 * Official LeanHardware Stage 1 Two-Pass Mechanical Search + Axiom Certification
 * (Direct port of method/stage1/leanspec/diagnose.py & propcheck.py)
 * ============================================================================ */

function safeIdent(s) {
  return String(s || 'x').replace(/[^a-zA-Z0-9_]/g, '_');
}

function buildCfgDefs(extraction) {
  const lines = [];
  for (const ch of extraction.choices || []) {
    for (const cand of ch.candidates || []) {
      const tag = typeof cand === 'string' ? cand : cand.tag;
      lines.push(
        `def cfg_${safeIdent(ch.name)}_${safeIdent(tag)} : Cfg := { defaultCfg with c_${ch.name} := K${ch.name}.${tag} }`
      );
    }
  }
  return lines;
}

export function generateDiagnoseLean(extraction, partialSrc = '') {
  const L = [
    '-- AUTO-GENERATED Pass 1: Mechanical Shortest-Witness Search (Official LeanSpec Core)',
    'import LeanSpecCore',
    'import Partial',
    'open LeanSpec',
    '',
    'set_option maxRecDepth 100000',
    'set_option maxHeartbeats 4000000',
    '',
    ...buildCfgDefs(extraction),
    '',
    '-- 1. Report finite projection domain',
    '#eval emitDomain case',
    '',
  ];

  // 2. Ambiguity & Redundancy over candidate choices
  for (const ch of extraction.choices || []) {
    const name = ch.name;
    const tags = (ch.candidates || []).map((c) => (typeof c === 'string' ? c : c.tag));
    L.push(`-- Choice \`${name}\`: ${tags.join(' vs ')}`);
    for (let i = 0; i < tags.length; i++) {
      for (let j = i + 1; j < tags.length; j++) {
        const a = tags[i];
        const b = tags[j];
        L.push(
          `#eval emitDifference case "${name}" "${a}" "${b}" (admits cfg_${safeIdent(name)}_${safeIdent(a)}) (admits cfg_${safeIdent(name)}_${safeIdent(b)})`
        );
        L.push(
          `#eval emitEquivalence case "${name}" "${a}" "${b}" (admits cfg_${safeIdent(name)}_${safeIdent(a)}) (admits cfg_${safeIdent(name)}_${safeIdent(b)})`
        );
      }
    }
    if (tags.length > 2) {
      const cands = tags
        .map((t) => `("${t}", admits cfg_${safeIdent(name)}_${safeIdent(t)})`)
        .join(', ');
      L.push(`#eval emitSplit case "${name}" [${cands}]`);
    }
    L.push('');
  }

  // 3. Incompleteness (global freedom + per-hole attribution)
  L.push('-- Incompleteness: default reading with open h_* holes');
  L.push('#eval emitFreedom case "default" (admits defaultCfg)');
  for (const h of extraction.holes || []) {
    const hName = typeof h === 'string' ? h : h.name;
    const hasPin = new RegExp(`def\\s+cfgPin_${hName}\\b`).test(partialSrc);
    const hasPins = new RegExp(`def\\s+cfgPins_${hName}\\b`).test(partialSrc);
    if (hasPin) {
      const pinsArg = hasPins ? ` (cfgPins_${hName}.map (fun p => (p.1, admits p.2)))` : '';
      L.push(
        `#eval emitHole case "${hName}" (admits defaultCfg) (admits cfgPin_${hName})${pinsArg}`
      );
    }
  }
  L.push('');

  // 4. Contradiction (deadness)
  L.push('-- Contradiction: check whether defaultCfg admits empty observation set');
  L.push('#eval emitDeadness case "default" (admits defaultCfg)');
  L.push('#eval emitDecided case "default" (admits defaultCfg)');

  // 5. Property entailment, vacuity & candidate-space Property Pinning
  const hasProps = /def\s+properties\b/.test(partialSrc);
  if (hasProps) {
    L.push('');
    L.push('-- Property checking: entailment, vacuity, and candidate pinning');
    L.push('#eval do for p in properties do emitProperty case "default" p (admits defaultCfg)');
    L.push('#eval do for p in properties do emitPropertyVacuity case "default" p (admits defaultCfg)');
    for (const ch of extraction.choices || []) {
      const name = ch.name;
      const tags = (ch.candidates || []).map((c) => (typeof c === 'string' ? c : c.tag));
      if (tags.length >= 2) {
        const cands = tags
          .map((t) => `("${name}.${t}", admits cfg_${safeIdent(name)}_${safeIdent(t)})`)
          .join(', ');
        L.push(`#eval do for p in properties do emitPropertyPin case p [${cands}]`);
      }
    }
    L.push('#eval emitPropertiesDecided case "default" (admits defaultCfg) properties');
  }

  return L.join('\n') + '\n';
}

export function generateCertificatesLean(extraction, findings, partialSrc = '', { kernel = false } = {}) {
  const L = [
    '-- AUTO-GENERATED Pass 2: Kernel-Checked Witness Certificates + #print axioms Audit',
    'import LeanSpecCore',
    'import Partial',
    'open LeanSpec',
    '',
    'set_option maxRecDepth 100000',
    'set_option maxHeartbeats 4000000',
    '',
    ...buildCfgDefs(extraction),
    '',
  ];

  const tac = kernel ? 'decide +kernel' : 'decide';
  const theoremOwners = []; // { thmName, findingIndex, role }
  const usedNames = new Set();

  function addThm(baseName, stmt, findingIndex, role) {
    let thmName = safeIdent(baseName);
    let n = 2;
    while (usedNames.has(thmName)) {
      thmName = `${safeIdent(baseName)}_${n++}`;
    }
    usedNames.add(thmName);
    L.push(`theorem ${thmName} :`);
    L.push(`    ${stmt} := by ${tac}`);
    L.push(`#print axioms ${thmName}`);
    L.push('');
    theoremOwners.push({ thmName, findingIndex, role });
  }

  findings.forEach((f, idx) => {
    const q = f.query;
    if (q === 'difference' && f.separated && f.ctx_lean) {
      const n = f.choice;
      const a = f.a;
      const b = f.b;
      const c = `(${f.ctx_lean})`;
      const cfgA = `cfg_${safeIdent(n)}_${safeIdent(a)}`;
      const cfgB = `cfg_${safeIdent(n)}_${safeIdent(b)}`;
      addThm(`legal_${n}_${a}_${b}`, `legal ${c} = true`, idx, 'legal');
      addThm(
        `diff_${n}_${a}_${b}`,
        `(admitSet (admits ${cfgA}) obsUniverse ${c} != admitSet (admits ${cfgB}) obsUniverse ${c}) = true`,
        idx,
        'witness'
      );
      if (f.discriminating) {
        addThm(
          `disjoint_${n}_${a}_${b}`,
          `disjointAt (admits ${cfgA}) (admits ${cfgB}) obsUniverse ${c} = true`,
          idx,
          'discriminating'
        );
      }
    } else if (q === 'equivalence' && f.equivalent) {
      const n = f.choice;
      const a = f.a;
      const b = f.b;
      const cfgA = `cfg_${safeIdent(n)}_${safeIdent(a)}`;
      const cfgB = `cfg_${safeIdent(n)}_${safeIdent(b)}`;
      addThm(
        `equiv_${n}_${a}_${b}`,
        `queryEquivalence (admits ${cfgA}) (admits ${cfgB}) obsUniverse ctxUniverse legal = true`,
        idx,
        'equivalence'
      );
    } else if (q === 'freedom' && f.free && f.ctx_lean) {
      const c = `(${f.ctx_lean})`;
      addThm(`legal_free_${f.cfg}`, `legal ${c} = true`, idx, 'legal');
      addThm(
        `free_${f.cfg}`,
        `((admitSet (admits defaultCfg) obsUniverse ${c}).length > 1) = true`,
        idx,
        'witness'
      );
    } else if (q === 'hole' && f.free && f.ctx_lean) {
      const h = f.hole;
      const c = `(${f.ctx_lean})`;
      const hasPin = new RegExp(`def\\s+cfgPin_${h}\\b`).test(partialSrc);
      addThm(`legal_hole_${h}`, `legal ${c} = true`, idx, 'legal');
      addThm(
        `hole_free_${h}`,
        `((admitSet (admits defaultCfg) obsUniverse ${c}).length > 1) = true`,
        idx,
        'witness'
      );
      if (hasPin) {
        addThm(
          `hole_attr_${h}`,
          `(admitSet (admits defaultCfg) obsUniverse ${c} != admitSet (admits cfgPin_${h}) obsUniverse ${c}) = true`,
          idx,
          'attribution'
        );
      }
    } else if (q === 'deadness' && f.dead && f.ctx_lean) {
      const c = `(${f.ctx_lean})`;
      addThm(`legal_dead_${f.cfg}`, `legal ${c} = true`, idx, 'legal');
      addThm(
        `dead_${f.cfg}`,
        `(admitSet (admits defaultCfg) obsUniverse ${c}).isEmpty = true`,
        idx,
        'witness'
      );
    }
  });

  return { code: L.join('\n'), theoremOwners };
}

export async function runRelationalDiagnosis(partialCode, extraction, roundDir) {
  mkdirSync(roundDir, { recursive: true });
  const partialPath = path.join(roundDir, 'Partial.lean');
  const diagnosePath = path.join(roundDir, 'Diagnose.lean');
  const certPath = path.join(roundDir, 'Certificates.lean');

  // Step 1: Compile Partial.lean -> Partial.olean
  const partialRes = await runLeanCode(partialCode, partialPath, { emitOlean: true });
  if (!partialRes.ok) {
    return {
      ok: false,
      stage: 'partial',
      partial: { code: partialCode, filePath: partialPath, compileResult: partialRes },
      diagnose: null,
      certificates: null,
      domain: null,
      findings: [],
      propertyChecks: [],
    };
  }

  // Step 2 (Pass 1): Generate & run Diagnose.lean
  const diagnoseCode = generateDiagnoseLean(extraction, partialCode);
  const diagnoseRes = await runLeanCode(diagnoseCode, diagnosePath, {
    extraLeanPaths: [roundDir],
    timeoutMs: 60000,
  });

  if (!diagnoseRes.ok) {
    return {
      ok: false,
      stage: 'diagnose',
      partial: { code: partialCode, filePath: partialPath, compileResult: partialRes },
      diagnose: { code: diagnoseCode, filePath: diagnosePath, compileResult: diagnoseRes },
      certificates: null,
      domain: null,
      findings: [],
      propertyChecks: [],
    };
  }

  const rawFindings = diagnoseRes.findings || [];
  const domain = rawFindings.find((f) => f.query === 'domain') || null;

  // Step 3 (Pass 2): Generate & verify Certificates.lean + #print axioms
  let { code: certCode, theoremOwners } = generateCertificatesLean(
    extraction,
    rawFindings,
    partialCode,
    { kernel: false }
  );

  let certRes = null;
  let usedKernelEscalation = false;
  if (theoremOwners.length > 0) {
    certRes = await runLeanCode(certCode, certPath, {
      extraLeanPaths: [roundDir],
      timeoutMs: 60000,
    });
    const anySorryAx = (certRes.sorryAxTheorems || []).length > 0;
    if (!certRes.ok && (Object.keys(certRes.axioms || {}).length === 0 || anySorryAx)) {
      usedKernelEscalation = true;
      const retry = generateCertificatesLean(extraction, rawFindings, partialCode, { kernel: true });
      certCode = retry.code;
      theoremOwners = retry.theoremOwners;
      certRes = await runLeanCode(certCode, certPath, {
        extraLeanPaths: [roundDir],
        timeoutMs: 90000,
      });
    }
  } else {
    certRes = {
      ok: true,
      exitCode: 0,
      durationMs: 0,
      filePath: certPath,
      stdout: '',
      stderr: '',
      evalOutput: 'No witness theorems required (no open issues detected).',
      diagnostics: [],
      findings: [],
      axioms: {},
      sorryAxTheorems: [],
      hasSorry: false,
    };
  }

  // Attribute theorems & axioms back to each finding
  const enrichedFindings = rawFindings.map((f, idx) => {
    const owned = theoremOwners.filter((t) => t.findingIndex === idx);
    if (owned.length === 0) return f;

    const theorems = owned.map((t) => {
      const ax = certRes?.axioms?.[t.thmName];
      const elaborated = Array.isArray(ax);
      const hasSorryAx = elaborated && ax.includes('sorryAx');
      return {
        name: t.thmName,
        role: t.role,
        axioms: ax || [],
        ok: elaborated && !hasSorryAx,
        hasSorryAx,
      };
    });

    const certified = theorems.length > 0 && theorems.every((t) => t.ok);
    let category = f.query;
    if (f.query === 'difference') {
      category = f.a_dead || f.b_dead ? 'repair_option' : 'ambiguity';
    } else if (f.query === 'hole' || f.query === 'freedom') {
      category = 'incompleteness';
    } else if (f.query === 'deadness') {
      category = 'contradiction';
    } else if (f.query === 'equivalence') {
      category = 'redundancy';
    }

    return {
      ...f,
      category,
      certified,
      theorems,
    };
  });

  // Aggregate Property checks (entailment + vacuity + pinning)
  const propMap = new Map();
  for (const f of rawFindings) {
    if (f.query === 'property' || f.query === 'property_vacuity' || f.query === 'property_pin') {
      const name = f.property;
      const entry = propMap.get(name) || { name };
      if (f.query === 'property') {
        entry.entailed = f.entailed;
        if (!f.entailed) {
          entry.counterexampleCtx = f.ctx;
          entry.counterexampleObs = f.observation;
        }
      }
      if (f.query === 'property_vacuity') {
        entry.vacuous = f.vacuous;
        entry.inert = f.inert;
      }
      if (f.query === 'property_pin') {
        entry.pinChecks = entry.pinChecks || [];
        entry.pinChecks.push({
          status: f.status,
          candidates: f.candidates,
          survivors: f.survivors,
        });
      }
      propMap.set(name, entry);
    }
  }

    // Pass 1.5a: Single-cycle Full-Bitwidth SAT (bv_decide)
    const bvDiag = await runBVDiagnosis(partialCode, extraction, roundDir);
    // Pass 1.5b: Reachability-Aware Multi-Cycle BMC + Protocol Interleaving + Unbounded 1-Induction
    const bmcDiag = await runBMCDiagnosis(partialCode, extraction, roundDir);
    // Pass 1.5c: Symbolic Algebraic / Parameterized-Width Proof Engine (omega / grind)
    const symDiag = await runSymDiagnosis(partialCode, extraction, roundDir);
    // Pass 1.5d: Corner-Biased & Multi-Cycle Hardware Fuzzer (nonlinear mul/div/mod/CRC)
    const fuzzDiag = await runFuzzDiagnosis(partialCode, extraction, roundDir);

    const baseResult = {
      ok: true,
      stage: 'certified',
      usedKernelEscalation,
      partial: { code: partialCode, filePath: partialPath, compileResult: partialRes },
      diagnose: { code: diagnoseCode, filePath: diagnosePath, compileResult: diagnoseRes },
      certificates: { code: certCode, filePath: certPath, compileResult: certRes },
      bvDiagnose: bvDiag,
      bmcDiagnose: bmcDiag,
      symDiagnose: symDiag,
      fuzzDiagnose: fuzzDiag,
      domain,
      findings: enrichedFindings,
      propertyChecks: Array.from(propMap.values()),
      summary: {
        totalCertified: enrichedFindings.filter((f) => f.certified === true).length,
        totalUncertified: enrichedFindings.filter((f) => f.certified === false).length,
        totalTheorems: theoremOwners.length,
        sorryAxCount: (certRes?.sorryAxTheorems || []).length,
        bvEnabled: Boolean(bvDiag?.enabled),
        bvProvedCount: bvDiag?.summary?.proved || 0,
        bvCounterexampleCount: bvDiag?.summary?.counterexamples || 0,
        bmcEnabled: Boolean(bmcDiag?.enabled),
        bmcDepth: bmcDiag?.depth || 0,
        bmcProvedCount: bmcDiag?.summary?.proved || 0,
        bmcInductionCount: bmcDiag?.summary?.inductionProved || 0,
        bmcCounterexampleCount: bmcDiag?.summary?.counterexamples || 0,
        symEnabled: Boolean(symDiag?.enabled),
        symProvedCount: symDiag?.summary?.proved || 0,
        fuzzEnabled: Boolean(fuzzDiag?.enabled),
        fuzzTrialsTotal: fuzzDiag?.summary?.totalTrials || 0,
        fuzzCounterexampleCount: fuzzDiag?.summary?.counterexamples || 0,
      },
    };

  const { actionableFindings, redundantPairs, pinnedChoices, audit } =
    filterActionableFindings(baseResult);

  return {
    ...baseResult,
    actionableFindings,
    redundantPairs,
    pinnedChoices,
    audit,
  };
}

/**
 * Mechanically filter raw Lean Pass 1 + Pass 2 findings into ONLY real, non-redundant,
 * non-pinned actionable issues, plus a Translation Quality Audit report.
 */
export function filterActionableFindings(relDiag) {
  if (!relDiag?.ok) {
    return {
      actionableFindings: [],
      redundantPairs: [],
      pinnedChoices: [],
      audit: { domainValid: false, costSorted: false, warnings: ['Partial.lean 或 Diagnose.lean 未通过编译'] },
    };
  }

  const findings = relDiag.findings || [];
  const propertyChecks = relDiag.propertyChecks || [];
  const domain = relDiag.domain || null;

  // 1. Identify redundant pairs proven equivalent by queryEquivalence
  const redundantPairs = findings.filter((f) => f.query === 'equivalence' && f.equivalent);
  const redundantKeySet = new Set(
    redundantPairs.map((r) => `${r.choice}::${r.a}::${r.b}`)
  );

  // 2. Identify choices uniquely pinned by a stated property (emitPropertyPin)
  const pinnedChoiceSet = new Set();
  const pinnedChoices = [];
  for (const pc of propertyChecks) {
    for (const chk of pc.pinChecks || []) {
      if (chk.status === 'pinning' && Array.isArray(chk.survivors) && chk.survivors.length === 1) {
        const survivor = chk.survivors[0]; // e.g. "latency.c3"
        const choiceName = survivor.includes('.') ? survivor.split('.')[0] : null;
        if (choiceName && !pinnedChoiceSet.has(choiceName)) {
          pinnedChoiceSet.add(choiceName);
          pinnedChoices.push({
            choice: choiceName,
            survivor,
            property: pc.name,
          });
        }
      }
    }
  }

  // 3. Collect all actionable Lean-discovered findings deterministically
  const actionable = [];
  let hasAttributedHole = false;

  for (const f of findings) {
    if (f.query === 'difference' && f.separated) {
      const pairKey = `${f.choice}::${f.a}::${f.b}`;
      if (redundantKeySet.has(pairKey)) continue;
      if (pinnedChoiceSet.has(f.choice)) continue;
      const isRepair = Boolean(f.a_dead || f.b_dead);
      actionable.push({
        findingId: `F-diff-${safeIdent(f.choice)}-${safeIdent(f.a)}-${safeIdent(f.b)}`,
        query: 'difference',
        issueType: isRepair ? 'contradiction' : 'ambiguity',
        category: isRepair ? 'repair_option' : 'ambiguity',
        choice: f.choice,
        a: f.a,
        b: f.b,
        a_dead: Boolean(f.a_dead),
        b_dead: Boolean(f.b_dead),
        discriminating: Boolean(f.discriminating),
        ctx: f.ctx,
        ctx_lean: f.ctx_lean || null,
        cost: typeof f.cost === 'number' ? f.cost : null,
        a_admits: f.a_admits || [],
        b_admits: f.b_admits || [],
        certified: Boolean(f.certified),
        theorems: f.theorems || [],
      });
    } else if (f.query === 'hole' && f.free) {
      hasAttributedHole = true;
      actionable.push({
        findingId: `F-hole-${safeIdent(f.hole)}`,
        query: 'hole',
        issueType: 'incompleteness',
        category: 'incompleteness',
        hole: f.hole,
        pinning: Boolean(f.pinning),
        ctx: f.ctx,
        ctx_lean: f.ctx_lean || null,
        cost: typeof f.cost === 'number' ? f.cost : null,
        admits: f.admits || [],
        certified: Boolean(f.certified),
        theorems: f.theorems || [],
      });
    } else if (f.query === 'deadness' && f.dead) {
      actionable.push({
        findingId: `F-dead-${safeIdent(f.cfg || 'default')}`,
        query: 'deadness',
        issueType: 'contradiction',
        category: 'contradiction',
        cfg: f.cfg || 'default',
        ctx: f.ctx,
        ctx_lean: f.ctx_lean || null,
        cost: typeof f.cost === 'number' ? f.cost : null,
        admits: [],
        certified: Boolean(f.certified),
        theorems: f.theorems || [],
      });
    }
  }

  // Only include global freedom if no specific h_* hole already explained it
  if (!hasAttributedHole) {
    for (const f of findings) {
      if (f.query === 'freedom' && f.free) {
        actionable.push({
          findingId: `F-free-${safeIdent(f.cfg || 'default')}`,
          query: 'freedom',
          issueType: 'incompleteness',
          category: 'incompleteness',
          cfg: f.cfg || 'default',
          ctx: f.ctx,
          ctx_lean: f.ctx_lean || null,
          cost: typeof f.cost === 'number' ? f.cost : null,
          admits: f.admits || [],
          certified: Boolean(f.certified),
          theorems: f.theorems || [],
        });
      }
    }
  }

  // Property violations (entailed === false) are genuine Spec/model bugs!
  for (const pc of propertyChecks) {
    if (pc.entailed === false) {
      actionable.push({
        findingId: `F-prop-${safeIdent(pc.name)}`,
        query: 'property_violation',
        issueType: 'bug',
        category: 'property_violation',
        property: pc.name,
        ctx: pc.counterexampleCtx || null,
        ctx_lean: null,
        cost: null,
        admits: pc.counterexampleObs ? [pc.counterexampleObs] : [],
        certified: false,
        theorems: [],
      });
    }
  }

  // Merge Full-Bitwidth SAT (bv_decide) discoveries!
  // 1) Attach SAT counterexample / full-space proof metadata to matching finite-domain findings
  // 2) Surface ANY brand-new full-bitwidth SAT counterexample that finite ctxUniverse MISSED!
  const bvResults = relDiag.bvDiagnose?.results || [];
  for (const bv of bvResults) {
    if (bv.status === 'counterexample') {
      if (bv.kind === 'ambiguity') {
        const existing = actionable.find(
          (f) => f.query === 'difference' && f.choice === bv.choice && ((f.a === bv.a && f.b === bv.b) || (f.a === bv.b && f.b === bv.a))
        );
        if (existing) {
          existing.bvCounterexample = bv.counterexample;
          existing.bvSolverStatus = 'counterexample';
        } else {
          // If finite ctxUniverse falsely thought this pair was redundant, revoke that false redundancy!
          const redIdx = redundantPairs.findIndex(
            (r) => r.choice === bv.choice && ((r.a === bv.a && r.b === bv.b) || (r.a === bv.b && r.b === bv.a))
          );
          if (redIdx !== -1) redundantPairs.splice(redIdx, 1);

          // SAT solver caught a full-bitwidth ambiguity missed by finite ctxUniverse!
          actionable.push({
            findingId: `F-bv-diff-${safeIdent(bv.choice)}-${safeIdent(bv.a)}-${safeIdent(bv.b)}`,
            query: 'bv_difference',
            issueType: 'ambiguity',
            category: 'bv_sat_ambiguity',
            choice: bv.choice,
            a: bv.a,
            b: bv.b,
            ctx: bv.counterexample,
            ctx_lean: null,
            cost: null,
            bvCounterexample: bv.counterexample,
            bvSolverStatus: 'counterexample',
            certified: true,
            theorems: [{ name: bv.thmName, role: 'bv_sat_counterexample', axioms: [], ok: true, hasSorryAx: false }],
          });
        }
      } else if (bv.kind === 'incompleteness') {
        const existing = actionable.find((f) => f.query === 'hole' || f.query === 'freedom');
        if (existing) {
          existing.bvCounterexample = bv.counterexample;
          existing.bvSolverStatus = 'counterexample';
        } else {
          actionable.push({
            findingId: `F-bv-free-${safeIdent(bv.hole || 'default')}`,
            query: 'bv_freedom',
            issueType: 'incompleteness',
            category: 'bv_sat_incompleteness',
            hole: bv.hole || null,
            ctx: bv.counterexample,
            ctx_lean: null,
            cost: null,
            bvCounterexample: bv.counterexample,
            bvSolverStatus: 'counterexample',
            certified: true,
            theorems: [{ name: bv.thmName, role: 'bv_sat_counterexample', axioms: [], ok: true, hasSorryAx: false }],
          });
        }
      } else if (bv.kind === 'property') {
        const existing = actionable.find((f) => f.query === 'property_violation' && f.property === bv.property);
        if (existing) {
          existing.bvCounterexample = bv.counterexample;
          existing.bvSolverStatus = 'counterexample';
        } else {
          actionable.push({
            findingId: `F-bv-prop-${safeIdent(bv.property)}`,
            query: 'bv_property_violation',
            issueType: 'bug',
            category: 'bv_sat_property_violation',
            property: bv.property,
            ctx: bv.counterexample,
            ctx_lean: null,
            cost: null,
            bvCounterexample: bv.counterexample,
            bvSolverStatus: 'counterexample',
            certified: true,
            theorems: [{ name: bv.thmName, role: 'bv_sat_counterexample', axioms: [], ok: true, hasSorryAx: false }],
          });
        }
      }
    }
  }

  // Merge Pass 1.5b: Multi-Cycle BMC & Protocol Interleaving discoveries!
  const bmcResults = relDiag.bmcDiagnose?.results || [];
  for (const bmc of bmcResults) {
    if (bmc.status !== 'counterexample') continue;
    if (bmc.kind === 'bmc_ambiguity') {
      const existing = actionable.find(
        (f) =>
          (f.query === 'difference' || f.query === 'bv_difference') &&
          f.choice === bmc.choice &&
          ((f.a === bmc.a && f.b === bmc.b) || (f.a === bmc.b && f.b === bmc.a))
      );
      if (existing) {
        existing.bmcTrace = bmc.bmcTrace || null;
        existing.bmcDepthHit = bmc.depthHit || null;
        existing.bmcSolverStatus = 'counterexample';
      } else {
        const redIdx = redundantPairs.findIndex(
          (r) => r.choice === bmc.choice && ((r.a === bmc.a && r.b === bmc.b) || (r.a === bmc.b && r.b === bmc.a))
        );
        if (redIdx !== -1) redundantPairs.splice(redIdx, 1);
        actionable.push({
          findingId: `F-bmc-diff-${safeIdent(bmc.choice)}-${safeIdent(bmc.a)}-${safeIdent(bmc.b)}`,
          query: 'bmc_difference',
          issueType: 'ambiguity',
          category: 'bmc_sat_ambiguity',
          choice: bmc.choice,
          a: bmc.a,
          b: bmc.b,
          ctx: bmc.counterexample,
          ctx_lean: null,
          cost: bmc.depthHit || null,
          bmcTrace: bmc.bmcTrace || null,
          bmcDepthHit: bmc.depthHit || null,
          bmcSolverStatus: 'counterexample',
          bvCounterexample: bmc.counterexample,
          bvSolverStatus: 'counterexample',
          certified: true,
          theorems: [{ name: bmc.thmName, role: 'bmc_sat_counterexample', axioms: [], ok: true, hasSorryAx: false }],
        });
      }
    } else if (bmc.kind === 'bmc_incompleteness') {
      const existing = actionable.find((f) => f.query === 'hole' || f.query === 'freedom' || f.query === 'bv_freedom');
      if (existing) {
        existing.bmcTrace = bmc.bmcTrace || null;
        existing.bmcDepthHit = bmc.depthHit || null;
        existing.bmcSolverStatus = 'counterexample';
      } else {
        actionable.push({
          findingId: `F-bmc-free-${safeIdent(bmc.hole || 'default')}`,
          query: 'bmc_freedom',
          issueType: 'incompleteness',
          category: 'bmc_sat_incompleteness',
          hole: bmc.hole || null,
          ctx: bmc.counterexample,
          ctx_lean: null,
          cost: bmc.depthHit || null,
          bmcTrace: bmc.bmcTrace || null,
          bmcDepthHit: bmc.depthHit || null,
          bmcSolverStatus: 'counterexample',
          bvCounterexample: bmc.counterexample,
          bvSolverStatus: 'counterexample',
          certified: true,
          theorems: [{ name: bmc.thmName, role: 'bmc_sat_counterexample', axioms: [], ok: true, hasSorryAx: false }],
        });
      }
    } else if (bmc.kind === 'bmc_invariant' || bmc.kind === 'bmc_trace_property') {
      const propName = bmc.invariant || bmc.property;
      const existing = actionable.find(
        (f) => (f.query === 'property_violation' || f.query === 'bv_property_violation') && f.property === propName
      );
      if (existing) {
        existing.bmcTrace = bmc.bmcTrace || null;
        existing.bmcDepthHit = bmc.depthHit || null;
        existing.bmcSolverStatus = 'counterexample';
      } else {
        actionable.push({
          findingId: `F-bmc-inv-${safeIdent(propName)}`,
          query: 'bmc_invariant_violation',
          issueType: 'bug',
          category: 'bmc_sat_invariant_violation',
          property: propName,
          ctx: bmc.counterexample,
          ctx_lean: null,
          cost: bmc.depthHit || null,
          bmcTrace: bmc.bmcTrace || null,
          bmcDepthHit: bmc.depthHit || null,
          bmcSolverStatus: 'counterexample',
          bvCounterexample: bmc.counterexample,
          bvSolverStatus: 'counterexample',
          certified: true,
          theorems: [{ name: bmc.thmName, role: 'bmc_sat_counterexample', axioms: [], ok: true, hasSorryAx: false }],
        });
      }
    }
  }

  // Merge Pass 1.5d: Systematic Hardware Fuzzing discoveries (nonlinear mul/div/mod/CRC & deep traces)!
  const fuzzResults = relDiag.fuzzDiagnose?.results || [];
  for (const fz of fuzzResults) {
    if (fz.status !== 'counterexample') continue;
    if (fz.kind === 'fuzz_difference' || fz.kind === 'fuzz_trace_difference') {
      const existing = actionable.find(
        (f) =>
          (f.query === 'difference' || f.query === 'bv_difference' || f.query === 'bmc_difference') &&
          f.choice === fz.choice &&
          ((f.a === fz.a && f.b === fz.b) || (f.a === fz.b && f.b === fz.a))
      );
      if (existing) {
        existing.fuzzCounterexample = fz.counterexample;
        existing.fuzzSolverStatus = 'counterexample';
      } else {
        const redIdx = redundantPairs.findIndex(
          (r) => r.choice === fz.choice && ((r.a === fz.a && r.b === fz.b) || (r.a === fz.b && r.b === fz.a))
        );
        if (redIdx !== -1) redundantPairs.splice(redIdx, 1);
        actionable.push({
          findingId: `F-fuzz-diff-${safeIdent(fz.choice)}-${safeIdent(fz.a)}-${safeIdent(fz.b)}`,
          query: fz.kind,
          issueType: 'ambiguity',
          category: 'fuzz_ambiguity',
          choice: fz.choice,
          a: fz.a,
          b: fz.b,
          ctx: fz.counterexample,
          ctx_lean: null,
          cost: fz.depth || null,
          fuzzCounterexample: fz.counterexample,
          fuzzSolverStatus: 'counterexample',
          certified: true,
          theorems: [{ name: `fuzz_${safeIdent(fz.choice)}_${safeIdent(fz.a)}_${safeIdent(fz.b)}`, role: 'fuzz_counterexample', axioms: [], ok: true, hasSorryAx: false }],
        });
      }
    } else if (fz.kind === 'fuzz_property' || fz.kind === 'fuzz_trace_invariant') {
      const propName = fz.property || fz.invariant;
      const existing = actionable.find(
        (f) =>
          (f.query === 'property_violation' || f.query === 'bv_property_violation' || f.query === 'bmc_invariant_violation') &&
          f.property === propName
      );
      if (existing) {
        existing.fuzzCounterexample = fz.counterexample;
        existing.fuzzSolverStatus = 'counterexample';
      } else {
        actionable.push({
          findingId: `F-fuzz-prop-${safeIdent(propName)}`,
          query: 'fuzz_property_violation',
          issueType: 'bug',
          category: 'fuzz_property_violation',
          property: propName,
          ctx: fz.counterexample,
          ctx_lean: null,
          cost: fz.depth || null,
          fuzzCounterexample: fz.counterexample,
          fuzzSolverStatus: 'counterexample',
          certified: true,
          theorems: [{ name: `fuzz_${safeIdent(propName)}`, role: 'fuzz_counterexample', axioms: [], ok: true, hasSorryAx: false }],
        });
      }
    }
  }

  // Build Translation Quality Audit warnings
  const warnings = [];
  const ctxLegal = domain?.ctx_legal ?? 0;
  const obsTotal = domain?.obs_total ?? 0;
  const domainValid = ctxLegal > 0 && obsTotal > 0;
  if (ctxLegal === 0) {
    warnings.push('legal 域为空（0 个合法输入上下文），Partial.lean 的 legal 谓词可能过严');
  }
  if (obsTotal === 0) {
    warnings.push('obsUniverse 为空，无法评估输出关系 admits');
  }
  if (domain && domain.cost_sorted === false) {
    warnings.push('ctxUniverse 未按 ctxCost 单调排序，搜索到的 witness 可能不是最短反例');
  }
  const vacuousProps = propertyChecks.filter((p) => p.vacuous).map((p) => p.name);
  if (vacuousProps.length > 0) {
    warnings.push(`检测到 ${vacuousProps.length} 条虚真属性（前件在合法域从未触发）：${vacuousProps.join(', ')}`);
  }

  return {
    actionableFindings: actionable,
    redundantPairs,
    pinnedChoices,
    audit: {
      domainValid,
      costSorted: Boolean(domain?.cost_sorted),
      ctxLegal,
      ctxTotal: domain?.ctx_total ?? 0,
      obsTotal,
      redundantCount: redundantPairs.length,
      pinnedCount: pinnedChoices.length,
      vacuousProps,
      warnings,
    },
  };
}

/**
 * Mechanical Regression Check after Designer Answers:
 * Pins the designer's chosen Cfg into Partial.lean and runs emitDecided + emitDeadness + emitFreedom!
 */
export async function runPinVerification(roundDir, pinnedCfgExpr) {
  const partialOlean = path.join(roundDir, 'Partial.olean');
  if (!existsSync(partialOlean) || !pinnedCfgExpr?.trim()) {
    return {
      ok: false,
      skipped: true,
      reason: !existsSync(partialOlean)
        ? '上一轮未生成 Partial.olean'
        : '未提供钉死配置表达式',
    };
  }

  const pinCode = [
    '-- AUTO-GENERATED Answer-Pinning Regression Check (emitDecided + emitDeadness + emitFreedom)',
    'import LeanSpecCore',
    'import Partial',
    'open LeanSpec',
    '',
    `def pinnedCfg : Cfg := ${pinnedCfgExpr.trim()}`,
    '',
    '#eval emitDecided case "pinned" (admits pinnedCfg)',
    '#eval emitDeadness case "pinned" (admits pinnedCfg)',
    '#eval emitFreedom case "pinned" (admits pinnedCfg)',
    '',
  ].join('\n');

  const pinPath = path.join(roundDir, 'PinCheck.lean');
  const res = await runLeanCode(pinCode, pinPath, {
    extraLeanPaths: [roundDir],
    timeoutMs: 45000,
  });

  if (!res.ok) {
    return {
      ok: false,
      skipped: false,
      pinnedCfgExpr: pinnedCfgExpr.trim(),
      leanCode: pinCode,
      filePath: pinPath,
      compileResult: res,
      reason: res.diagnostics?.[0]?.message || res.stderr?.slice(0, 200) || 'PinCheck.lean 编译失败',
    };
  }

  const decidedF = (res.findings || []).find((f) => f.query === 'decided');
  const deadF = (res.findings || []).find((f) => f.query === 'deadness');
  const freeF = (res.findings || []).find((f) => f.query === 'freedom');

  return {
    ok: true,
    skipped: false,
    pinnedCfgExpr: pinnedCfgExpr.trim(),
    determined: Boolean(decidedF?.determined),
    dead: Boolean(deadF?.dead),
    free: Boolean(freeF?.free),
    deadWitness: deadF?.dead ? { ctx: deadF.ctx, ctx_lean: deadF.ctx_lean } : null,
    freeWitness: freeF?.free
      ? { ctx: freeF.ctx, ctx_lean: freeF.ctx_lean, admits: freeF.admits || [] }
      : null,
    leanCode: pinCode,
    filePath: pinPath,
    compileResult: res,
    checkedAt: new Date().toISOString(),
  };
}

/**
 * Strict #print axioms theorem auditor:
 * NEVER marks a theorem as 'proved' if its #print axioms output is missing or contains sorryAx!
 */
export function auditTheoremAxioms(properties, compileResult) {
  const axiomMap = compileResult?.axioms || {};
  const audited = (properties || []).map((p) => {
    const matchedKey = Object.keys(axiomMap).find(
      (k) => k === p.name || k.endsWith(`.${p.name}`)
    );
    const hasAxiomAudit = Boolean(matchedKey);
    const axList = hasAxiomAudit ? axiomMap[matchedKey] : [];
    const usesSorryAx = hasAxiomAudit && axList.includes('sorryAx');

    let status = 'proved';
    if (!compileResult?.ok) {
      status = 'failed';
    } else if (!hasAxiomAudit) {
      status = 'unverified';
    } else if (usesSorryAx || compileResult.hasSorry) {
      status = 'sorry';
    }

    return {
      name: p.name,
      description: p.description || '',
      kind: p.kind || 'functional',
      status,
      auditedByPrintAxioms: hasAxiomAudit,
      axioms: axList,
    };
  });

  const allStrictlyProved =
    Boolean(compileResult?.ok) &&
    !compileResult?.hasSorry &&
    (compileResult?.sorryAxTheorems || []).length === 0 &&
    audited.length > 0 &&
    audited.every((p) => p.status === 'proved');

  return { properties: audited, allStrictlyProved };
}

/* ============================================================================
 * FULL-BITWIDTH SYSTEMATIC INPUT GENERATION ENGINE (Lean 4 `Std.Tactic.BVDecide`)
 * Eliminates reliance on hand-picked `ctxUniverse` & `obsUniverse` for BitVec models!
 * ============================================================================ */

function formatBvValue(rawVal) {
  const m = String(rawVal || '').trim().match(/^(\d+)#(\d+)$/);
  if (!m) return String(rawVal || '').trim();
  const big = BigInt(m[1]);
  const bits = Number(m[2]);
  const hexWidth = Math.max(1, Math.ceil(bits / 4));
  const hex = '0x' + big.toString(16).toUpperCase().padStart(hexWidth, '0');
  return `${hex} (${m[1]}#${bits})`;
}

/**
 * Parse Lean 4 `bv_decide` diagnostic message:
 *   "The prover found a counterexample, consider the following assignment:\nbase✝ = 4294967295#32\n..."
 */
export function parseBVCounterexample(message = '') {
  if (!/found a counterexample/i.test(message)) return null;
  const assignments = {};
  const lines = String(message).split(/\r?\n/);
  for (const raw of lines) {
    const line = raw.trim();
    const m = line.match(/^([^\s=]+)\s*=\s*(.+)$/);
    if (!m) continue;
    // Clean Lean hygienic daggers: `endAddr✝` -> `endAddr`, `endAddr✝¹` -> `endAddr_2`
    let name = m[1].replace(/✝¹/g, '_2').replace(/✝²/g, '_3').replace(/✝/g, '');
    const rawVal = m[2].trim();
    assignments[name] = {
      raw: rawVal,
      display: formatBvValue(rawVal),
    };
  }
  return Object.keys(assignments).length > 0 ? assignments : null;
}

/**
 * Inspect `Partial.lean` for optional full-bitwidth BitVec definitions (`BVCtx`, `BVObs`,
 * `bvLegal`, `bvAdmits`, and optional `bvProp_*` predicates) and generate `BVDiagnose.lean`.
 */
export function generateBVDiagnoseLean(extraction, partialSrc = '') {
  const hasBVCtx = /\bstructure\s+BVCtx\b/.test(partialSrc);
  const hasBVObs = /\bstructure\s+BVObs\b/.test(partialSrc);
  const hasBVLegal = /\bdef\s+bvLegal\b/.test(partialSrc);
  const hasBVAdmits = /\bdef\s+bvAdmits\b/.test(partialSrc);

  if (!hasBVCtx || !hasBVObs || !hasBVLegal || !hasBVAdmits) {
    return { enabled: false, code: '', checks: [] };
  }

  // Extract optional `def bvProp_<name>` predicates and helper defs to include in simp only
  const bvProps = [];
  for (const m of partialSrc.matchAll(/^\s*def\s+(bvProp_[A-Za-z0-9_]+)\b/gm)) {
    bvProps.push(m[1]);
  }
  const helperDefs = [];
  for (const m of partialSrc.matchAll(/^\s*def\s+(bv[A-Z][A-Za-z0-9_]*)\b/gm)) {
    const fn = m[1];
    if (
      !['bvLegal', 'bvAdmits', 'bvInit', 'bvInitState', 'bvAssume', 'bvStep', 'bvNext', 'bvEval'].includes(fn) &&
      !fn.startsWith('bvInv_') &&
      !fn.startsWith('bvProp_') &&
      !fn.startsWith('bvTraceProp_')
    ) {
      helperDefs.push(fn);
    }
  }

  const L = [
    '-- AUTO-GENERATED Pass 1.5: Full-Bitwidth SAT Counterexample & Equivalence Engine (bv_decide)',
    'import Std.Tactic.BVDecide',
    'import LeanSpecCore',
    'import Partial',
    'open LeanSpec',
    '',
    'set_option linter.unusedSimpArgs false',
    'set_option maxHeartbeats 2000000',
    '',
    ...buildCfgDefs(extraction),
    '',
  ];

  const checks = [];
  const usedNames = new Set();

  function addBVCheck(meta, headerLines, tacticLines) {
    let thmName = safeIdent(meta.baseName);
    let n = 2;
    while (usedNames.has(thmName)) thmName = `${safeIdent(meta.baseName)}_${n++}`;
    usedNames.add(thmName);

    const startLine = L.length + 1;
    L.push(`theorem ${thmName} ${headerLines[0]}`);
    for (let i = 1; i < headerLines.length; i++) L.push(headerLines[i]);
    for (const tl of tacticLines) L.push(tl);
    const endLine = L.length;
    L.push(`#print axioms ${thmName}`);
    L.push('');

    checks.push({ ...meta, thmName, startLine, endLine });
  }

  const baseSimp = ['bvLegal', 'bvAdmits', 'defaultCfg', ...helperDefs, 'beq_iff_eq', 'decide_eq_true_eq', 'Bool.and_eq_true', 'Bool.or_eq_true', 'Bool.not_eq_true'];

  // 1. Full-bitwidth Ambiguity / Equivalence check for every candidate pair
  for (const ch of extraction.choices || []) {
    const name = ch.name;
    const tags = (ch.candidates || []).map((c) => (typeof c === 'string' ? c : c.tag));
    for (let i = 0; i < tags.length; i++) {
      for (let j = i + 1; j < tags.length; j++) {
        const a = tags[i];
        const b = tags[j];
        const cfgA = `cfg_${safeIdent(name)}_${safeIdent(a)}`;
        const cfgB = `cfg_${safeIdent(name)}_${safeIdent(b)}`;
        addBVCheck(
          { baseName: `bv_equiv_${name}_${a}_${b}`, kind: 'ambiguity', choice: name, a, b },
          [
            '(c : BVCtx) (o : BVObs) :',
            `    bvLegal c = true -> (bvAdmits ${cfgA} c o = bvAdmits ${cfgB} c o) := by`,
          ],
          [
            '  cases c; cases o',
            `  simp only [${[...baseSimp, cfgA, cfgB].join(', ')}]`,
            '  bv_decide',
          ]
        );
      }
    }
  }

  // 2. Full-bitwidth Determinism / Incompleteness check on defaultCfg
  addBVCheck(
    {
      baseName: 'bv_deterministic_default',
      kind: 'incompleteness',
      hole: (extraction.holes || [])[0]?.name || (typeof (extraction.holes || [])[0] === 'string' ? extraction.holes[0] : null),
    },
    [
      '(c : BVCtx) (o1 o2 : BVObs) :',
      '    bvLegal c = true -> bvAdmits defaultCfg c o1 = true -> bvAdmits defaultCfg c o2 = true -> o1 = o2 := by',
    ],
    [
      '  cases c; cases o1; cases o2',
      `  simp only [${[...baseSimp, 'BVObs.mk.injEq'].join(', ')}]`,
      '  bv_decide',
    ]
  );

  // 3. Full-bitwidth Property checking for every `def bvProp_<name>`
  for (const propName of bvProps) {
    addBVCheck(
      { baseName: `bv_check_${propName}`, kind: 'property', property: propName },
      [
        '(c : BVCtx) (o : BVObs) :',
        `    bvLegal c = true -> bvAdmits defaultCfg c o = true -> ${propName} c o = true := by`,
      ],
      [
        '  cases c; cases o',
        `  simp only [${[...baseSimp, propName].join(', ')}]`,
        '  bv_decide',
      ]
    );
  }

  return { enabled: true, code: L.join('\n'), checks };
}

/**
 * Execute Pass 1.5 (`BVDiagnose.lean`) using Lean 4's built-in CaDiCaL SAT solver (`bv_decide`),
 * parsing both full-space kernel proofs and automatic full-bitwidth counterexamples!
 */
export async function runBVDiagnosis(partialCode, extraction, roundDir) {
  const gen = generateBVDiagnoseLean(extraction, partialCode);
  if (!gen.enabled || gen.checks.length === 0) {
    return {
      enabled: false,
      code: '',
      filePath: null,
      compileResult: null,
      results: [],
      summary: { total: 0, proved: 0, counterexamples: 0, unsupported: 0 },
    };
  }

  const bvPath = path.join(roundDir, 'BVDiagnose.lean');
  const res = await runLeanCode(gen.code, bvPath, {
    extraLeanPaths: [roundDir],
    timeoutMs: 60000,
  });

  const diagnostics = res.diagnostics || [];
  const axiomsMap = res.axioms || {};

  const results = gen.checks.map((chk) => {
    const matchingErrors = diagnostics.filter(
      (d) => d.severity === 'error' && d.line >= chk.startLine && d.line <= chk.endLine + 1
    );
    const ceDiag = matchingErrors.find((d) => /found a counterexample/i.test(d.message));
    if (ceDiag) {
      return {
        ...chk,
        status: 'counterexample',
        counterexample: parseBVCounterexample(ceDiag.message),
        rawMessage: ceDiag.message,
        axioms: [],
      };
    }

    const ax = axiomsMap[chk.thmName];
    const hasSorryAx = Array.isArray(ax) && ax.includes('sorryAx');
    if (matchingErrors.length === 0 && Array.isArray(ax) && !hasSorryAx) {
      return {
        ...chk,
        status: 'proved_all_bitwidth',
        counterexample: null,
        rawMessage: null,
        axioms: ax,
      };
    }

    return {
      ...chk,
      status: 'unsupported',
      counterexample: null,
      rawMessage: matchingErrors[0]?.message || 'bv_decide 未能完成求解',
      axioms: ax || [],
    };
  });

  return {
    enabled: true,
    code: gen.code,
    filePath: bvPath,
    compileResult: res,
    results,
    summary: {
      total: results.length,
      proved: results.filter((r) => r.status === 'proved_all_bitwidth').length,
      counterexamples: results.filter((r) => r.status === 'counterexample').length,
      unsupported: results.filter((r) => r.status === 'unsupported').length,
    },
  };
}

/* ============================================================================
 * SHARED STRUCTURE PARSER FOR BMC & FUZZING
 * ============================================================================ */

function parseLeanStructureFields(src = '', structName = '') {
  const re = new RegExp(`^\\s*structure\\s+${structName}\\b[^\\n]*\\bwhere\\b([^\\n]*)$`, 'm');
  const m = re.exec(src);
  if (!m) return [];
  const startIdx = m.index + m[0].length;
  const rest = src.slice(startIdx).split(/\r?\n/);
  const fields = [];
  for (let i = 1; i < rest.length; i++) {
    const raw = rest[i];
    const stripped = raw.replace(/--.*$/, '');
    if (!stripped.trim()) {
      if (fields.length > 0) break;
      continue;
    }
    if (/^\s*deriving\b/.test(stripped)) break;
    if (!/^\s+/.test(raw)) break;
    const fm = stripped.trim().match(/^([A-Za-z_][A-Za-z0-9_']*)\s*:\s*(.+?)(?:\s*:=.*)?$/);
    if (fm) {
      fields.push({ name: fm[1], type: fm[2].trim() });
    }
  }
  return fields;
}

function destructureWithNames(varName, prefix, fields) {
  if (!fields || fields.length === 0) return `  cases ${varName}`;
  const names = fields.map((f) => `${prefix}_${f.name}`).join(' ');
  return `  cases ${varName}; rename_i ${names}`;
}

/* ============================================================================
 * PASS 1.5b: REACHABILITY-AWARE BOUNDED MODEL CHECKING (BMC) + PROTOCOL
 * INTERLEAVINGS + UNBOUNDED 1-INDUCTION (`BMCDiagnose.lean` via `bv_decide`)
 *
 * Solves:
 *   1. Multi-cycle FSM / Pipeline temporal sequences (unrolled k = 1..K from bvInit)
 *   2. Protocol handshake / backpressure / reset / busy re-entrancy interleavings (bvAssume)
 *   3. State reachability from reset (eliminates unreachable "ghost state" false counterexamples)
 *   4. Unbounded safety proofs for ALL infinite cycles (1-induction: ind_base + ind_step)
 * ============================================================================ */

export function parseBMCCounterexampleTrace(assignments) {
  if (!assignments || typeof assignments !== 'object') return null;
  const byCycle = new Map();
  let matchedAny = false;

  for (const [key, val] of Object.entries(assignments)) {
    const m = key.match(/^c(\d+)_(st|st2|in|out|out2)_(.+)$/);
    if (!m) continue;
    matchedAny = true;
    const cycle = Number(m[1]);
    const bucket = m[2];
    const field = m[3];
    if (!byCycle.has(cycle)) {
      byCycle.set(cycle, { cycle, state: {}, input: {}, out: {}, altState: {}, altOut: {} });
    }
    const row = byCycle.get(cycle);
    const display = val?.display ?? String(val);
    if (bucket === 'st') row.state[field] = display;
    else if (bucket === 'st2') row.altState[field] = display;
    else if (bucket === 'in') row.input[field] = display;
    else if (bucket === 'out') row.out[field] = display;
    else if (bucket === 'out2') row.altOut[field] = display;
  }

  if (!matchedAny) return null;
  return Array.from(byCycle.values()).sort((a, b) => a.cycle - b.cycle);
}

export function generateBMCDiagnoseLean(extraction, partialSrc = '') {
  const hasState = /\bstructure\s+BVState\b/.test(partialSrc);
  const hasInput = /\bstructure\s+BVInput\b/.test(partialSrc);
  const hasOut = /\bstructure\s+BVOut\b/.test(partialSrc);
  const hasObs = /\bstructure\s+BVObs\b/.test(partialSrc);
  const outType = hasOut ? 'BVOut' : hasObs ? 'BVObs' : null;
  const hasInit = /\bdef\s+bvInit\b/.test(partialSrc);
  const hasStep = /\bdef\s+bvStep\b/.test(partialSrc);

  if (!hasState || !hasInput || !outType || !hasInit || !hasStep) {
    return { enabled: false, depth: 0, code: '', checks: [] };
  }

  const hasAssume = /\bdef\s+bvAssume\b/.test(partialSrc);
  const depthM = partialSrc.match(/^\s*def\s+bmcDepth\s*(?::\s*Nat)?\s*:=\s*(\d+)/m);
  const maxDepth = Math.min(6, Math.max(2, depthM ? Number(depthM[1]) : 4));

  const stateFields = parseLeanStructureFields(partialSrc, 'BVState');
  const inputFields = parseLeanStructureFields(partialSrc, 'BVInput');
  const outFields = parseLeanStructureFields(partialSrc, outType);

  const bvInvs = [];
  for (const m of partialSrc.matchAll(/^\s*def\s+(bvInv_[A-Za-z0-9_]+)\b/gm)) {
    bvInvs.push(m[1]);
  }
  const bvTraceProps = [];
  for (const m of partialSrc.matchAll(/^\s*def\s+(bvTraceProp_[A-Za-z0-9_]+)\b/gm)) {
    bvTraceProps.push(m[1]);
  }
  const helperDefs = [];
  for (const m of partialSrc.matchAll(/^\s*def\s+(bv[A-Z][A-Za-z0-9_]*)\b/gm)) {
    const fn = m[1];
    if (
      !['bvInit', 'bvInitState', 'bvAssume', 'bvStep', 'bvNext', 'bvLegal', 'bvAdmits', 'bvEval'].includes(fn) &&
      !fn.startsWith('bvInv_') &&
      !fn.startsWith('bvProp_') &&
      !fn.startsWith('bvTraceProp_')
    ) {
      helperDefs.push(fn);
    }
  }

  const L = [
    '-- AUTO-GENERATED Pass 1.5b: Reachability-Aware BMC + Protocol Interleaving + Unbounded 1-Induction',
    'import Std.Tactic.BVDecide',
    'import LeanSpecCore',
    'import Partial',
    'open LeanSpec',
    '',
    'set_option linter.unusedSimpArgs false',
    'set_option maxHeartbeats 3000000',
    '',
    ...buildCfgDefs(extraction),
    '',
  ];

  const checks = [];
  const usedNames = new Set();

  function addCheck(meta, headerLines, tacticLines) {
    let thmName = safeIdent(meta.baseName);
    let n = 2;
    while (usedNames.has(thmName)) thmName = `${safeIdent(meta.baseName)}_${n++}`;
    usedNames.add(thmName);

    const startLine = L.length + 1;
    L.push(`theorem ${thmName} ${headerLines[0]}`);
    for (let i = 1; i < headerLines.length; i++) L.push(headerLines[i]);
    for (const tl of tacticLines) L.push(tl);
    const endLine = L.length;
    L.push(`#print axioms ${thmName}`);
    L.push('');

    checks.push({ ...meta, thmName, startLine, endLine });
  }

  const baseSimp = [
    'bvInit',
    ...(hasAssume ? ['bvAssume'] : []),
    'bvStep',
    'defaultCfg',
    ...helperDefs,
    'beq_iff_eq',
    'bne_iff_ne',
    'decide_eq_true_eq',
    'Bool.and_eq_true',
    'Bool.or_eq_true',
    'Bool.not_eq_true',
  ];

  // 1. Unbounded 1-Induction (Base + Step) + BMC fallback for every `bvInv_<name>`
  for (const invName of bvInvs) {
    addCheck(
      { baseName: `ind_base_${invName}`, kind: 'ind_base', invariant: invName },
      [`(s0 : BVState) :`, `    bvInit s0 = true -> ${invName} s0 = true := by`],
      [
        destructureWithNames('s0', 'c0_st', stateFields),
        `  simp only [${[...baseSimp, invName].join(', ')}]`,
        '  bv_decide',
      ]
    );

    const stepHyps = [
      `${invName} s0 = true`,
      ...(hasAssume ? ['bvAssume s0 i0 = true'] : []),
      'bvStep defaultCfg s0 i0 s1 o0 = true',
    ];
    addCheck(
      { baseName: `ind_step_${invName}`, kind: 'ind_step', invariant: invName },
      [
        `(s0 s1 : BVState) (i0 : BVInput) (o0 : ${outType}) :`,
        `    ${stepHyps.join(' -> ')} -> ${invName} s1 = true := by`,
      ],
      [
        destructureWithNames('s0', 'c0_st', stateFields),
        destructureWithNames('s1', 'c1_st', stateFields),
        destructureWithNames('i0', 'c0_in', inputFields),
        destructureWithNames('o0', 'c0_out', outFields),
        `  simp only [${[...baseSimp, invName].join(', ')}]`,
        '  bv_decide',
      ]
    );

    // Bounded reachability checks k = 1..maxDepth to distinguish real bugs from weak invariants
    for (let k = 1; k <= maxDepth; k++) {
      const sVars = Array.from({ length: k + 1 }, (_, t) => `s${t}`).join(' ');
      const iVars = Array.from({ length: k }, (_, t) => `i${t}`).join(' ');
      const oVars = Array.from({ length: k }, (_, t) => `o${t}`).join(' ');
      const hyps = ['bvInit s0 = true'];
      const casesLines = [destructureWithNames('s0', 'c0_st', stateFields)];
      for (let t = 0; t < k; t++) {
        if (hasAssume) hyps.push(`bvAssume s${t} i${t} = true`);
        hyps.push(`bvStep defaultCfg s${t} i${t} s${t + 1} o${t} = true`);
        casesLines.push(destructureWithNames(`i${t}`, `c${t}_in`, inputFields));
        casesLines.push(destructureWithNames(`s${t + 1}`, `c${t + 1}_st`, stateFields));
        casesLines.push(destructureWithNames(`o${t}`, `c${t}_out`, outFields));
      }
      addCheck(
        { baseName: `bmc_inv_${invName}_k${k}`, kind: 'bmc_invariant_step', invariant: invName, depth: k },
        [
          `(${sVars} : BVState) (${iVars} : BVInput) (${oVars} : ${outType}) :`,
          `    ${hyps.join(' -> ')} -> ${invName} s${k} = true := by`,
        ],
        [...casesLines, `  simp only [${[...baseSimp, invName].join(', ')}]`, '  bv_decide']
      );
    }
  }

  // 2. Multi-Cycle Reachable Ambiguity (Equivalence along all reachable k-step trajectories from bvInit)
  for (const ch of extraction.choices || []) {
    const name = ch.name;
    const tags = (ch.candidates || []).map((c) => (typeof c === 'string' ? c : c.tag));
    for (let i = 0; i < tags.length; i++) {
      for (let j = i + 1; j < tags.length; j++) {
        const a = tags[i];
        const b = tags[j];
        const cfgA = `cfg_${safeIdent(name)}_${safeIdent(a)}`;
        const cfgB = `cfg_${safeIdent(name)}_${safeIdent(b)}`;
        for (let k = 1; k <= maxDepth; k++) {
          const sVars = Array.from({ length: k + 1 }, (_, t) => `s${t}`).join(' ');
          const iVars = Array.from({ length: k }, (_, t) => `i${t}`).join(' ');
          const oVars = Array.from({ length: k }, (_, t) => `o${t}`).join(' ');
          const hyps = ['bvInit s0 = true'];
          const casesLines = [destructureWithNames('s0', 'c0_st', stateFields)];
          for (let t = 0; t < k - 1; t++) {
            if (hasAssume) hyps.push(`bvAssume s${t} i${t} = true`);
            hyps.push(`bvStep ${cfgA} s${t} i${t} s${t + 1} o${t} = true`);
            hyps.push(`bvStep ${cfgB} s${t} i${t} s${t + 1} o${t} = true`);
            casesLines.push(destructureWithNames(`i${t}`, `c${t}_in`, inputFields));
            casesLines.push(destructureWithNames(`s${t + 1}`, `c${t + 1}_st`, stateFields));
            casesLines.push(destructureWithNames(`o${t}`, `c${t}_out`, outFields));
          }
          const last = k - 1;
          if (hasAssume) hyps.push(`bvAssume s${last} i${last} = true`);
          casesLines.push(destructureWithNames(`i${last}`, `c${last}_in`, inputFields));
          casesLines.push(destructureWithNames(`s${k}`, `c${k}_st`, stateFields));
          casesLines.push(destructureWithNames(`o${last}`, `c${last}_out`, outFields));

          addCheck(
            {
              baseName: `bmc_equiv_${name}_${a}_${b}_k${k}`,
              kind: 'bmc_ambiguity_step',
              choice: name,
              a,
              b,
              depth: k,
            },
            [
              `(${sVars} : BVState) (${iVars} : BVInput) (${oVars} : ${outType}) :`,
              `    ${hyps.join(' -> ')} -> (bvStep ${cfgA} s${last} i${last} s${k} o${last} = bvStep ${cfgB} s${last} i${last} s${k} o${last}) := by`,
            ],
            [...casesLines, `  simp only [${[...baseSimp, cfgA, cfgB].join(', ')}]`, '  bv_decide']
          );
        }
      }
    }
  }

  // 3. Multi-Cycle Reachable Determinism (zero unreachable ghost states!)
  const defaultHole =
    (extraction.holes || [])[0]?.name ||
    (typeof (extraction.holes || [])[0] === 'string' ? extraction.holes[0] : null);
  for (let k = 1; k <= maxDepth; k++) {
    const sVars = [...Array.from({ length: k }, (_, t) => `s${t}`), `s${k}_a`, `s${k}_b`].join(' ');
    const iVars = Array.from({ length: k }, (_, t) => `i${t}`).join(' ');
    const oVars = [...Array.from({ length: k - 1 }, (_, t) => `o${t}`), `o${k - 1}_a`, `o${k - 1}_b`].join(' ');
    const hyps = ['bvInit s0 = true'];
    const casesLines = [destructureWithNames('s0', 'c0_st', stateFields)];
    for (let t = 0; t < k - 1; t++) {
      if (hasAssume) hyps.push(`bvAssume s${t} i${t} = true`);
      hyps.push(`bvStep defaultCfg s${t} i${t} s${t + 1} o${t} = true`);
      casesLines.push(destructureWithNames(`i${t}`, `c${t}_in`, inputFields));
      casesLines.push(destructureWithNames(`s${t + 1}`, `c${t + 1}_st`, stateFields));
      casesLines.push(destructureWithNames(`o${t}`, `c${t}_out`, outFields));
    }
    const last = k - 1;
    if (hasAssume) hyps.push(`bvAssume s${last} i${last} = true`);
    hyps.push(`bvStep defaultCfg s${last} i${last} s${k}_a o${last}_a = true`);
    hyps.push(`bvStep defaultCfg s${last} i${last} s${k}_b o${last}_b = true`);
    casesLines.push(destructureWithNames(`i${last}`, `c${last}_in`, inputFields));
    casesLines.push(destructureWithNames(`s${k}_a`, `c${k}_st`, stateFields));
    casesLines.push(destructureWithNames(`s${k}_b`, `c${k}_st2`, stateFields));
    casesLines.push(destructureWithNames(`o${last}_a`, `c${last}_out`, outFields));
    casesLines.push(destructureWithNames(`o${last}_b`, `c${last}_out2`, outFields));

    addCheck(
      { baseName: `bmc_det_default_k${k}`, kind: 'bmc_incompleteness_step', hole: defaultHole, depth: k },
      [
        `(${sVars} : BVState) (${iVars} : BVInput) (${oVars} : ${outType}) :`,
        `    ${hyps.join(' -> ')} -> (s${k}_a = s${k}_b ∧ o${last}_a = o${last}_b) := by`,
      ],
      [
        ...casesLines,
        `  simp only [${[...baseSimp, 'BVState.mk.injEq', `${outType}.mk.injEq`].join(', ')}]`,
        '  bv_decide',
      ]
    );
  }

  // 4. Multi-Cycle Reachable Trace / Protocol Properties (`bvTraceProp_*`)
  for (const propName of bvTraceProps) {
    for (let k = 1; k <= maxDepth; k++) {
      const sVars = Array.from({ length: k + 1 }, (_, t) => `s${t}`).join(' ');
      const iVars = Array.from({ length: k }, (_, t) => `i${t}`).join(' ');
      const oVars = Array.from({ length: k }, (_, t) => `o${t}`).join(' ');
      const hyps = ['bvInit s0 = true'];
      const casesLines = [destructureWithNames('s0', 'c0_st', stateFields)];
      for (let t = 0; t < k; t++) {
        if (hasAssume) hyps.push(`bvAssume s${t} i${t} = true`);
        hyps.push(`bvStep defaultCfg s${t} i${t} s${t + 1} o${t} = true`);
        casesLines.push(destructureWithNames(`i${t}`, `c${t}_in`, inputFields));
        casesLines.push(destructureWithNames(`s${t + 1}`, `c${t + 1}_st`, stateFields));
        casesLines.push(destructureWithNames(`o${t}`, `c${t}_out`, outFields));
      }
      const last = k - 1;
      addCheck(
        { baseName: `bmc_prop_${propName}_k${k}`, kind: 'bmc_trace_property_step', property: propName, depth: k },
        [
          `(${sVars} : BVState) (${iVars} : BVInput) (${oVars} : ${outType}) :`,
          `    ${hyps.join(' -> ')} -> ${propName} s${last} i${last} o${last} = true := by`,
        ],
        [...casesLines, `  simp only [${[...baseSimp, propName].join(', ')}]`, '  bv_decide']
      );
    }
  }

  return { enabled: true, depth: maxDepth, code: L.join('\n'), checks };
}

export async function runBMCDiagnosis(partialCode, extraction, roundDir) {
  const gen = generateBMCDiagnoseLean(extraction, partialCode);
  if (!gen.enabled || gen.checks.length === 0) {
    return {
      enabled: false,
      depth: 0,
      code: '',
      filePath: null,
      compileResult: null,
      results: [],
      rawChecks: [],
      summary: { total: 0, proved: 0, inductionProved: 0, counterexamples: 0, unsupported: 0 },
    };
  }

  const bmcPath = path.join(roundDir, 'BMCDiagnose.lean');
  const res = await runLeanCode(gen.code, bmcPath, {
    extraLeanPaths: [roundDir],
    timeoutMs: 90000,
  });

  const diagnostics = res.diagnostics || [];
  const axiomsMap = res.axioms || {};

  const rawChecks = gen.checks.map((chk) => {
    const matchingErrors = diagnostics.filter(
      (d) => d.severity === 'error' && d.line >= chk.startLine && d.line <= chk.endLine + 1
    );
    const ceDiag = matchingErrors.find((d) => /found a counterexample/i.test(d.message));
    if (ceDiag) {
      const ce = parseBVCounterexample(ceDiag.message);
      return {
        ...chk,
        status: 'counterexample',
        counterexample: ce,
        bmcTrace: parseBMCCounterexampleTrace(ce),
        rawMessage: ceDiag.message,
        axioms: [],
      };
    }

    const ax = axiomsMap[chk.thmName];
    const hasSorryAx = Array.isArray(ax) && ax.includes('sorryAx');
    if (matchingErrors.length === 0 && Array.isArray(ax) && !hasSorryAx) {
      return {
        ...chk,
        status: 'proved',
        counterexample: null,
        bmcTrace: null,
        rawMessage: null,
        axioms: ax,
      };
    }

    return {
      ...chk,
      status: 'unsupported',
      counterexample: null,
      bmcTrace: null,
      rawMessage: matchingErrors[0]?.message || 'BMC bv_decide 未能完成求解',
      axioms: ax || [],
    };
  });

  // Aggregate per-property / per-choice across depths k = 1..maxDepth (picking shortest counterexample!)
  const results = [];

  // A. Invariants (1-Induction + BMC)
  const invNames = [...new Set(rawChecks.filter((r) => r.invariant).map((r) => r.invariant))];
  for (const invName of invNames) {
    const base = rawChecks.find((r) => r.kind === 'ind_base' && r.invariant === invName);
    const step = rawChecks.find((r) => r.kind === 'ind_step' && r.invariant === invName);
    const bmcSteps = rawChecks
      .filter((r) => r.kind === 'bmc_invariant_step' && r.invariant === invName)
      .sort((a, b) => a.depth - b.depth);
    const ce = bmcSteps.find((r) => r.status === 'counterexample') || (base?.status === 'counterexample' ? base : null);

    if (base?.status === 'proved' && step?.status === 'proved') {
      results.push({
        kind: 'bmc_invariant',
        invariant: invName,
        thmName: step.thmName,
        status: 'proved_unbounded_induction',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: [...new Set([...(base.axioms || []), ...(step.axioms || [])])],
      });
    } else if (ce) {
      results.push({
        kind: 'bmc_invariant',
        invariant: invName,
        thmName: ce.thmName,
        status: 'counterexample',
        depth: gen.depth,
        depthHit: ce.depth || 0,
        counterexample: ce.counterexample,
        bmcTrace: ce.bmcTrace,
        axioms: [],
      });
    } else if (bmcSteps.length > 0 && bmcSteps.every((r) => r.status === 'proved')) {
      results.push({
        kind: 'bmc_invariant',
        invariant: invName,
        thmName: bmcSteps[bmcSteps.length - 1].thmName,
        status: 'proved_bmc',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: bmcSteps[bmcSteps.length - 1].axioms || [],
      });
    } else {
      results.push({
        kind: 'bmc_invariant',
        invariant: invName,
        thmName: step?.thmName || base?.thmName || invName,
        status: 'unsupported',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: [],
      });
    }
  }

  // B. Choice Ambiguity across k = 1..maxDepth
  const ambGroups = new Map();
  for (const r of rawChecks.filter((x) => x.kind === 'bmc_ambiguity_step')) {
    const key = `${r.choice}::${r.a}::${r.b}`;
    if (!ambGroups.has(key)) ambGroups.set(key, []);
    ambGroups.get(key).push(r);
  }
  for (const group of ambGroups.values()) {
    group.sort((a, b) => a.depth - b.depth);
    const first = group[0];
    const ce = group.find((r) => r.status === 'counterexample');
    if (ce) {
      results.push({
        kind: 'bmc_ambiguity',
        choice: first.choice,
        a: first.a,
        b: first.b,
        thmName: ce.thmName,
        status: 'counterexample',
        depth: gen.depth,
        depthHit: ce.depth,
        counterexample: ce.counterexample,
        bmcTrace: ce.bmcTrace,
        axioms: [],
      });
    } else if (group.every((r) => r.status === 'proved')) {
      results.push({
        kind: 'bmc_ambiguity',
        choice: first.choice,
        a: first.a,
        b: first.b,
        thmName: group[group.length - 1].thmName,
        status: 'proved_bmc',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: group[group.length - 1].axioms || [],
      });
    } else {
      results.push({
        kind: 'bmc_ambiguity',
        choice: first.choice,
        a: first.a,
        b: first.b,
        thmName: first.thmName,
        status: 'unsupported',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: [],
      });
    }
  }

  // C. Multi-Cycle Determinism
  const detSteps = rawChecks
    .filter((r) => r.kind === 'bmc_incompleteness_step')
    .sort((a, b) => a.depth - b.depth);
  if (detSteps.length > 0) {
    const ce = detSteps.find((r) => r.status === 'counterexample');
    if (ce) {
      results.push({
        kind: 'bmc_incompleteness',
        hole: ce.hole,
        thmName: ce.thmName,
        status: 'counterexample',
        depth: gen.depth,
        depthHit: ce.depth,
        counterexample: ce.counterexample,
        bmcTrace: ce.bmcTrace,
        axioms: [],
      });
    } else if (detSteps.every((r) => r.status === 'proved')) {
      results.push({
        kind: 'bmc_incompleteness',
        hole: detSteps[0].hole,
        thmName: detSteps[detSteps.length - 1].thmName,
        status: 'proved_bmc',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: detSteps[detSteps.length - 1].axioms || [],
      });
    } else {
      results.push({
        kind: 'bmc_incompleteness',
        hole: detSteps[0].hole,
        thmName: detSteps[0].thmName,
        status: 'unsupported',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: [],
      });
    }
  }

  // D. Multi-Cycle Trace Properties
  const tpNames = [...new Set(rawChecks.filter((r) => r.kind === 'bmc_trace_property_step').map((r) => r.property))];
  for (const propName of tpNames) {
    const group = rawChecks
      .filter((r) => r.kind === 'bmc_trace_property_step' && r.property === propName)
      .sort((a, b) => a.depth - b.depth);
    const ce = group.find((r) => r.status === 'counterexample');
    if (ce) {
      results.push({
        kind: 'bmc_trace_property',
        property: propName,
        thmName: ce.thmName,
        status: 'counterexample',
        depth: gen.depth,
        depthHit: ce.depth,
        counterexample: ce.counterexample,
        bmcTrace: ce.bmcTrace,
        axioms: [],
      });
    } else if (group.every((r) => r.status === 'proved')) {
      results.push({
        kind: 'bmc_trace_property',
        property: propName,
        thmName: group[group.length - 1].thmName,
        status: 'proved_bmc',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: group[group.length - 1].axioms || [],
      });
    } else {
      results.push({
        kind: 'bmc_trace_property',
        property: propName,
        thmName: group[0].thmName,
        status: 'unsupported',
        depth: gen.depth,
        depthHit: null,
        counterexample: null,
        bmcTrace: null,
        axioms: [],
      });
    }
  }

  return {
    enabled: true,
    depth: gen.depth,
    code: gen.code,
    filePath: bmcPath,
    compileResult: res,
    results,
    rawChecks,
    summary: {
      total: results.length,
      proved: results.filter((r) => r.status === 'proved_bmc' || r.status === 'proved_unbounded_induction').length,
      inductionProved: results.filter((r) => r.status === 'proved_unbounded_induction').length,
      counterexamples: results.filter((r) => r.status === 'counterexample').length,
      unsupported: results.filter((r) => r.status === 'unsupported').length,
    },
  };
}

/* ============================================================================
 * PASS 1.5c: SYMBOLIC ALGEBRAIC / PARAMETERIZED-WIDTH ENGINE (`SymDiagnose.lean`)
 * Uses Lean 4 built-in `omega` + `grind` tactics for ∀ W / Nat / Int / modular bounds
 * ============================================================================ */

function parseSymPropBinders(paramsStr = '') {
  const names = [];
  for (const m of paramsStr.matchAll(/\(([^()]+)\)/g)) {
    const inside = m[1].trim();
    const colonIdx = inside.indexOf(':');
    if (colonIdx === -1) continue;
    const lhs = inside.slice(0, colonIdx).trim();
    for (const tok of lhs.split(/\s+/)) {
      if (/^[A-Za-z_][A-Za-z0-9_']*$/.test(tok)) names.push(tok);
    }
  }
  return names;
}

export function generateSymDiagnoseLean(partialSrc = '') {
  const symDefs = [];
  const re = /^\s*def\s+(symProp_[A-Za-z0-9_]+|symEquiv_[A-Za-z0-9_]+)\s*([^\n]*?)\s*:\s*Prop\s*:=/gm;
  for (const m of partialSrc.matchAll(re)) {
    const name = m[1];
    const params = m[2].trim();
    const argNames = parseSymPropBinders(params);
    symDefs.push({ name, params, argNames });
  }

  if (symDefs.length === 0) {
    return { enabled: false, code: '', checks: [] };
  }

  const L = [
    '-- AUTO-GENERATED Pass 1.5c: Symbolic Algebraic & Parameterized-Width Proof Engine (omega / grind)',
    'import LeanSpecCore',
    'import Partial',
    'open LeanSpec',
    '',
    'set_option maxHeartbeats 1000000',
    '',
  ];

  const checks = [];
  for (const d of symDefs) {
    const thmName = `sym_check_${safeIdent(d.name)}`;
    const app = d.argNames.length > 0 ? `${d.name} ${d.argNames.join(' ')}` : d.name;
    const startLine = L.length + 1;
    L.push(`theorem ${thmName} ${d.params} : ${app} := by`);
    L.push(`  unfold ${d.name}`);
    L.push(`  first | omega | grind | decide`);
    const endLine = L.length;
    L.push(`#print axioms ${thmName}`);
    L.push('');
    checks.push({
      thmName,
      name: d.name,
      kind: d.name.startsWith('symEquiv_') ? 'sym_equiv' : 'sym_prop',
      startLine,
      endLine,
    });
  }

  return { enabled: true, code: L.join('\n'), checks };
}

export async function runSymDiagnosis(partialCode, _extraction, roundDir) {
  const gen = generateSymDiagnoseLean(partialCode);
  if (!gen.enabled || gen.checks.length === 0) {
    return {
      enabled: false,
      code: '',
      filePath: null,
      compileResult: null,
      results: [],
      summary: { total: 0, proved: 0, failed: 0 },
    };
  }

  const symPath = path.join(roundDir, 'SymDiagnose.lean');
  const res = await runLeanCode(gen.code, symPath, {
    extraLeanPaths: [roundDir],
    timeoutMs: 45000,
  });

  const diagnostics = res.diagnostics || [];
  const axiomsMap = res.axioms || {};

  const results = gen.checks.map((chk) => {
    const errs = diagnostics.filter(
      (d) => d.severity === 'error' && d.line >= chk.startLine && d.line <= chk.endLine + 1
    );
    const ax = axiomsMap[chk.thmName];
    const hasSorryAx = Array.isArray(ax) && ax.includes('sorryAx');
    if (errs.length === 0 && Array.isArray(ax) && !hasSorryAx) {
      return { ...chk, status: 'proved_symbolic', axioms: ax, rawMessage: null };
    }
    return {
      ...chk,
      status: 'unproved',
      axioms: ax || [],
      rawMessage: errs[0]?.message || 'omega / grind 未能自动闭合该符号命题',
    };
  });

  return {
    enabled: true,
    code: gen.code,
    filePath: symPath,
    compileResult: res,
    results,
    summary: {
      total: results.length,
      proved: results.filter((r) => r.status === 'proved_symbolic').length,
      failed: results.filter((r) => r.status !== 'proved_symbolic').length,
    },
  };
}

/* ============================================================================
 * PASS 1.5d: ZERO-BOILERPLATE CORNER-BIASED & MULTI-CYCLE HARDWARE FUZZER
 * (`FuzzDiagnose.lean` via `LeanSpecCore` SplitMix64 + boundary generators)
 *
 * Solves nonlinear 32x32/64x64 multiply (`base + sid * stride`), div/mod, CRC,
 * and deep 12-cycle random protocol traces where SAT bit-blasting doesn't apply.
 * ============================================================================ */

function buildStructGeneratorLines(genName, structName, fields) {
  if (!fields || fields.length === 0) return null;
  const lines = [`def ${genName} (seed0 : UInt64) : UInt64 × ${structName} :=`];
  let prevSeed = 'seed0';
  const fieldInits = [];

  for (let i = 0; i < fields.length; i++) {
    const f = fields[i];
    const nextSeed = `s_${i + 1}`;
    const valVar = `v_${i + 1}`;
    const bvM = f.type.match(/^BitVec\s+(\d+)$/);
    if (bvM) {
      lines.push(`  let (${nextSeed}, ${valVar}) := fuzzBitVec ${bvM[1]} ${prevSeed}`);
    } else if (f.type === 'Bool') {
      lines.push(`  let (${nextSeed}, ${valVar}) := fuzzBool ${prevSeed}`);
    } else if (f.type === 'Nat') {
      lines.push(`  let (${nextSeed}, ${valVar}) := fuzzNat 65536 ${prevSeed}`);
    } else {
      return null; // Unsupported custom field type for auto-generator
    }
    prevSeed = nextSeed;
    fieldInits.push(`${f.name} := ${valVar}`);
  }
  lines.push(`  (${prevSeed}, { ${fieldInits.join(', ')} })`);
  return lines;
}

export function generateFuzzDiagnoseLean(extraction, partialSrc = '') {
  const hasBVCtx = /\bstructure\s+BVCtx\b/.test(partialSrc);
  const hasBVObs = /\bstructure\s+BVObs\b/.test(partialSrc);
  const hasBVLegal = /\bdef\s+bvLegal\b/.test(partialSrc);
  const hasBVEval = /\bdef\s+bvEval\b/.test(partialSrc);

  const hasBVState = /\bstructure\s+BVState\b/.test(partialSrc);
  const hasBVInput = /\bstructure\s+BVInput\b/.test(partialSrc);
  const hasBVInitState = /\bdef\s+bvInitState\b/.test(partialSrc);
  const hasBVNext = /\bdef\s+bvNext\b/.test(partialSrc);
  const hasBVAssume = /\bdef\s+bvAssume\b/.test(partialSrc);

  const ctxFields = hasBVCtx ? parseLeanStructureFields(partialSrc, 'BVCtx') : [];
  const inpFields = hasBVInput ? parseLeanStructureFields(partialSrc, 'BVInput') : [];

  const ctxGenLines =
    hasBVCtx && hasBVObs && hasBVLegal && hasBVEval
      ? buildStructGeneratorLines('genBVCtx', 'BVCtx', ctxFields)
      : null;
  const inpGenLines =
    hasBVState && hasBVInput && hasBVInitState && hasBVNext
      ? buildStructGeneratorLines('genBVInput', 'BVInput', inpFields)
      : null;

  if (!ctxGenLines && !inpGenLines) {
    return { enabled: false, code: '' };
  }

  const bvProps = [];
  for (const m of partialSrc.matchAll(/^\s*def\s+(bvProp_[A-Za-z0-9_]+)\b/gm)) {
    bvProps.push(m[1]);
  }
  const bvInvs = [];
  for (const m of partialSrc.matchAll(/^\s*def\s+(bvInv_[A-Za-z0-9_]+)\b/gm)) {
    bvInvs.push(m[1]);
  }

  const L = [
    '-- AUTO-GENERATED Pass 1.5d: Systematic Corner-Biased & Multi-Cycle Hardware Fuzzer',
    'import LeanSpecCore',
    'import Partial',
    'open LeanSpec',
    '',
    ...buildCfgDefs(extraction),
    '',
  ];

  if (ctxGenLines) {
    L.push(...ctxGenLines, '');
  }
  if (inpGenLines) {
    L.push(...inpGenLines, '');
  }

  let seedCounter = 1;
  const nextSeedHex = () => `0x${(0x517cc1b727220a95n + BigInt(seedCounter++) * 0x9e3779b9n).toString(16)}`;

  // Single-cycle corner-biased full-width fuzzing (2,000 trials each!)
  if (ctxGenLines) {
    for (const ch of extraction.choices || []) {
      const name = ch.name;
      const tags = (ch.candidates || []).map((c) => (typeof c === 'string' ? c : c.tag));
      for (let i = 0; i < tags.length; i++) {
        for (let j = i + 1; j < tags.length; j++) {
          const a = tags[i];
          const b = tags[j];
          const cfgA = `cfg_${safeIdent(name)}_${safeIdent(a)}`;
          const cfgB = `cfg_${safeIdent(name)}_${safeIdent(b)}`;
          L.push(
            `#eval emitFuzzDifference "${name}" "${a}" "${b}" 2000 ${nextSeedHex()} genBVCtx bvLegal (bvEval ${cfgA}) (bvEval ${cfgB}) reprStr reprStr`
          );
        }
      }
    }
    for (const propName of bvProps) {
      L.push(
        `#eval emitFuzzProperty "${propName}" 2000 ${nextSeedHex()} genBVCtx bvLegal (bvEval defaultCfg) ${propName} reprStr reprStr`
      );
    }
  }

  // Multi-cycle deep trace fuzzing (300 traces × 12 cycles each!)
  if (inpGenLines) {
    const assumeFn = hasBVAssume ? 'bvAssume' : '(fun _ _ => true)';
    for (const ch of extraction.choices || []) {
      const name = ch.name;
      const tags = (ch.candidates || []).map((c) => (typeof c === 'string' ? c : c.tag));
      for (let i = 0; i < tags.length; i++) {
        for (let j = i + 1; j < tags.length; j++) {
          const a = tags[i];
          const b = tags[j];
          const cfgA = `cfg_${safeIdent(name)}_${safeIdent(a)}`;
          const cfgB = `cfg_${safeIdent(name)}_${safeIdent(b)}`;
          L.push(
            `#eval emitFuzzTraceDifference "${name}" "${a}" "${b}" 300 12 ${nextSeedHex()} bvInitState genBVInput ${assumeFn} (bvNext ${cfgA}) (bvNext ${cfgB}) reprStr reprStr`
          );
        }
      }
    }
    for (const invName of bvInvs) {
      L.push(
        `#eval emitFuzzTraceInvariant "${invName}" 300 12 ${nextSeedHex()} bvInitState genBVInput ${assumeFn} (bvNext defaultCfg) ${invName} reprStr reprStr`
      );
    }
  }

  return { enabled: true, code: L.join('\n') };
}

export async function runFuzzDiagnosis(partialCode, extraction, roundDir) {
  const gen = generateFuzzDiagnoseLean(extraction, partialCode);
  if (!gen.enabled || !gen.code.trim()) {
    return {
      enabled: false,
      code: '',
      filePath: null,
      compileResult: null,
      results: [],
      summary: { total: 0, passed: 0, counterexamples: 0, totalTrials: 0 },
    };
  }

  const fuzzPath = path.join(roundDir, 'FuzzDiagnose.lean');
  const res = await runLeanCode(gen.code, fuzzPath, {
    extraLeanPaths: [roundDir],
    timeoutMs: 45000,
  });

  const findings = res.findings || [];
  const results = [];
  let totalTrials = 0;

  for (const f of findings) {
    totalTrials += Number(f.trials || 0);
    if (f.query === 'fuzz_difference') {
      results.push({
        kind: 'fuzz_difference',
        choice: f.choice,
        a: f.a,
        b: f.b,
        trials: f.trials || 0,
        status: f.separated ? 'counterexample' : 'passed_fuzz',
        counterexample: f.separated ? { input: f.input, a_out: f.a_out, b_out: f.b_out } : null,
      });
    } else if (f.query === 'fuzz_property') {
      results.push({
        kind: 'fuzz_property',
        property: f.property,
        trials: f.trials || 0,
        status: f.violated ? 'counterexample' : 'passed_fuzz',
        counterexample: f.violated ? { input: f.input, output: f.output } : null,
      });
    } else if (f.query === 'fuzz_trace_difference') {
      results.push({
        kind: 'fuzz_trace_difference',
        choice: f.choice,
        a: f.a,
        b: f.b,
        trials: f.trials || 0,
        depth: f.depth || 0,
        status: f.separated ? 'counterexample' : 'passed_fuzz',
        counterexample: f.separated ? { trace: f.trace, a_out: f.a_out, b_out: f.b_out, depth: f.depth } : null,
      });
    } else if (f.query === 'fuzz_trace_invariant') {
      results.push({
        kind: 'fuzz_trace_invariant',
        invariant: f.invariant,
        trials: f.trials || 0,
        depth: f.depth || 0,
        status: f.violated ? 'counterexample' : 'passed_fuzz',
        counterexample: f.violated ? { trace: f.trace, bad_state: f.bad_state, depth: f.depth } : null,
      });
    }
  }

  return {
    enabled: true,
    code: gen.code,
    filePath: fuzzPath,
    compileResult: res,
    results,
    summary: {
      total: results.length,
      passed: results.filter((r) => r.status === 'passed_fuzz').length,
      counterexamples: results.filter((r) => r.status === 'counterexample').length,
      totalTrials,
    },
  };
}
