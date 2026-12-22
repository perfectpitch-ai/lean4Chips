import React from 'react';

function isBinarySeries(values = []) {
  return values.length > 0 && values.every((v) => v === '0' || v === '1' || v === 'L' || v === 'H');
}

function ScopeBinaryWave({ values, highlightCols, color = '#38bdf8' }) {
  const cellW = 58;
  const h = 28;
  const width = values.length * cellW;
  const yHigh = 5;
  const yLow = 23;

  const points = [];
  values.forEach((val, idx) => {
    const isHigh = val === '1' || val === 'H';
    const y = isHigh ? yHigh : yLow;
    const x0 = idx * cellW;
    const x1 = (idx + 1) * cellW;
    if (idx === 0) {
      points.push(`M ${x0} ${y} L ${x1} ${y}`);
    } else {
      const prevHigh = values[idx - 1] === '1' || values[idx - 1] === 'H';
      const prevY = prevHigh ? yHigh : yLow;
      if (prevY !== y) {
        points.push(`L ${x0} ${y} L ${x1} ${y}`);
      } else {
        points.push(`L ${x1} ${y}`);
      }
    }
  });

  return (
    <svg width={width} height={h} className="block overflow-visible" aria-hidden="true">
      {/* Logic Analyzer Trigger Divergence Band */}
      {values.map((_, idx) =>
        highlightCols.has(idx) ? (
          <g key={`hl-${idx}`}>
            <rect
              x={idx * cellW + 1}
              y={0}
              width={cellW - 2}
              height={h}
              fill="rgba(251, 113, 133, 0.16)"
              rx={2}
            />
            <line
              x1={idx * cellW + 1}
              y1={0}
              x2={idx * cellW + 1}
              y2={h}
              stroke="rgba(251, 113, 133, 0.55)"
              strokeDasharray="2 2"
            />
          </g>
        ) : null
      )}
      {values.map((_, idx) => (
        <line
          key={`grid-${idx}`}
          x1={idx * cellW}
          y1={0}
          x2={idx * cellW}
          y2={h}
          stroke="rgba(148, 163, 184, 0.12)"
        />
      ))}
      <path d={points.join(' ')} fill="none" stroke={color} strokeWidth="2" strokeLinejoin="round" />
      {values.map((val, idx) => (
        <text
          key={`lbl-${idx}`}
          x={idx * cellW + cellW / 2}
          y={17}
          textAnchor="middle"
          fontSize="11"
          fontFamily="JetBrains Mono, monospace"
          fill={highlightCols.has(idx) ? '#fda4af' : '#cbd5e1'}
          fontWeight={highlightCols.has(idx) ? '600' : '400'}
        >
          {val}
        </text>
      ))}
    </svg>
  );
}

function ScopeBusRow({ values, highlightCols, accentBorder = 'border-[#253344]', accentText = 'text-[#bae6fd]' }) {
  return (
    <div className="flex items-center gap-[2px]">
      {values.map((val, idx) => {
        const diff = highlightCols.has(idx);
        return (
          <div
            key={idx}
            style={{ width: 56 }}
            className={`h-6 px-1 text-[11px] font-mono num flex items-center justify-center border rounded-[2px] truncate ${
              diff
                ? 'bg-[#3b1522] border-[#fb7185] text-[#fecdd3] font-semibold'
                : `bg-[#101822] ${accentBorder} ${accentText}`
            }`}
            title={val}
          >
            {val}
          </div>
        );
      })}
    </div>
  );
}

export function WaveformTrace({ trace }) {
  if (!trace || !trace.cycles || trace.cycles.length === 0) return null;

  const { cycles, stimulus = [], models = [] } = trace;

  const divergeBySignal = new Map();
  if (models.length >= 2) {
    const signalNames = new Set();
    models.forEach((m) => (m.signals || []).forEach((s) => signalNames.add(s.signal)));
    for (const sig of signalNames) {
      const cols = new Set();
      for (let c = 0; c < cycles.length; c++) {
        const vals = models
          .map((m) => (m.signals || []).find((s) => s.signal === sig)?.values?.[c])
          .filter((v) => v !== undefined);
        if (new Set(vals).size > 1) {
          cols.add(c);
        }
      }
      divergeBySignal.set(sig, cols);
    }
  }

  // Oscilloscope phosphor colors: Cyan (S1), Amber (S2), Emerald (S3)
  const modelStyles = [
    { stroke: '#38bdf8', border: 'border-[#1d4d63]', text: 'text-[#7dd3fc]' },
    { stroke: '#fbbf24', border: 'border-[#614717]', text: 'text-[#fde68a]' },
    { stroke: '#34d399', border: 'border-[#19543e]', text: 'text-[#6ee7b7]' },
  ];

  return (
    <div className="mt-3 rounded-[6px] border border-[#1f2a38] scope-grid overflow-hidden">
      {/* Scope Header Strip */}
      <div className="px-3 py-1.5 bg-[#0d1218] border-b border-[#1b2533] flex items-center justify-between gap-2 flex-wrap">
        <div className="flex items-center gap-2 text-[11px] font-mono text-[#93a0b2]">
          <span className="w-2 h-2 rounded-full bg-[#38bdf8]" />
          <span>LEAN 4 LOGIC ANALYZER · #eval TRACE</span>
        </div>
        <span className="text-[11px] font-mono text-[#fda4af]">
          红色标尺 = 分歧周期
        </span>
      </div>

      {/* Oscilloscope Channels */}
      <div className="p-3 overflow-x-auto scope-scroll">
        <div className="min-w-max space-y-2">
          {/* Cycle Timebase Ruler */}
          <div className="flex items-center pb-1 border-b border-[#1b2430]">
            <div className="w-32 shrink-0 text-[11px] font-mono text-[#6e7d91] pr-3 text-right">
              CLK
            </div>
            <div className="flex">
              {cycles.map((c, idx) => (
                <div
                  key={idx}
                  style={{ width: 58 }}
                  className="text-center text-[11px] font-mono font-semibold text-[#93a0b2] num"
                >
                  {c}
                </div>
              ))}
            </div>
          </div>

          {/* Stimulus Channels */}
          {stimulus.map((sig, idx) => (
            <div key={`in-${idx}`} className="flex items-center">
              <div className="w-32 shrink-0 pr-3 text-right font-mono text-[12px] text-[#cbd5e1] truncate">
                <span className="text-[10px] text-[#6e7d91] mr-1.5">IN</span>
                {sig.signal}
              </div>
              {isBinarySeries(sig.values) ? (
                <ScopeBinaryWave values={sig.values} highlightCols={new Set()} color="#e2e8f0" />
              ) : (
                <ScopeBusRow
                  values={sig.values}
                  highlightCols={new Set()}
                  accentBorder="border-[#2a3647]"
                  accentText="text-[#e2e8f0]"
                />
              )}
            </div>
          ))}

          {/* Candidate Model Channels */}
          {models.map((m, mIdx) => {
            const st = modelStyles[mIdx % modelStyles.length];
            return (
              <div key={`m-${mIdx}`} className="pt-2 border-t border-[#18212d] space-y-1.5">
                <div className="text-[11px] font-mono font-semibold pl-1 flex items-center gap-2" style={{ color: st.stroke }}>
                  <span className="w-2.5 h-0.5 inline-block" style={{ backgroundColor: st.stroke }} />
                  <span>{m.modelName}</span>
                </div>
                {(m.signals || []).map((sig, sIdx) => {
                  const diffCols = divergeBySignal.get(sig.signal) || new Set();
                  return (
                    <div key={`ms-${sIdx}`} className="flex items-center">
                      <div className="w-32 shrink-0 pr-3 text-right font-mono text-[12px] text-[#cfd8e3] truncate">
                        {sig.signal}
                      </div>
                      {isBinarySeries(sig.values) ? (
                        <ScopeBinaryWave
                          values={sig.values}
                          highlightCols={diffCols}
                          color={st.stroke}
                        />
                      ) : (
                        <ScopeBusRow
                          values={sig.values}
                          highlightCols={diffCols}
                          accentBorder={st.border}
                          accentText={st.text}
                        />
                      )}
                    </div>
                  );
                })}
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}
