import React, { useState, useRef, useEffect } from 'react';
import {
  Bot,
  CheckCircle2,
  ChevronDown,
  ChevronRight,
  CircleDot,
  Loader2,
  Menu,
  Plus,
  RefreshCw,
  Settings,
  ShieldCheck,
  Sparkles,
  Trash2,
  X,
} from 'lucide-react';

function CourtSealMark() {
  return (
    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true" className="shrink-0">
      <rect x="1.5" y="1.5" width="21" height="21" rx="5" fill="#131922" stroke="#d4a03a" strokeWidth="1.2" />
      <path d="M15.5 7.5H9.5V13.5H15.5" stroke="#faf8f3" strokeWidth="1.8" strokeLinecap="square" />
      <path d="M8.5 16.5H15.5" stroke="#34d399" strokeWidth="1.8" strokeLinecap="square" />
    </svg>
  );
}

export function HeaderBar({
  sessions,
  currentSession,
  health,
  selectedRoundIndex,
  showingProof,
  onSelectSession,
  onSelectRound,
  onSelectProof,
  onOpenNewModal,
  onOpenSettings,
  onToggleMode,
  onDeleteSession,
  onRefreshHealth,
}) {
  const [dropdownOpen, setDropdownOpen] = useState(false);
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);
  const dropRef = useRef(null);

  useEffect(() => {
    const handler = (e) => {
      if (dropRef.current && !dropRef.current.contains(e.target)) {
        setDropdownOpen(false);
      }
    };
    document.addEventListener('mousedown', handler);
    return () => document.removeEventListener('mousedown', handler);
  }, []);

  const leanReady = health?.lean?.available;
  const rounds = currentSession?.rounds || [];
  const proofOk =
    currentSession?.consistencyCheck?.compileResult?.ok &&
    !currentSession?.consistencyCheck?.compileResult?.hasSorry;
  const isBusy = ['formalizing', 'diagnosing', 'revising', 'proving'].includes(
    currentSession?.status
  );

  return (
    <header className="h-12 bg-[var(--rail-bg)] border-b border-[var(--rail-border)] px-3.5 sm:px-4 flex items-center justify-between gap-3 shrink-0 z-30">
      {/* Left: Brand Seal + Session Switcher H1 */}
      <div className="flex items-center gap-2.5 min-w-0">
        <div className="flex items-center gap-2 shrink-0">
          <CourtSealMark />
          <span className="text-[12px] font-mono font-semibold tracking-tight text-[#d4a03a] hidden xl:inline">
            LeanHardware
          </span>
        </div>

        <span className="text-[#2c3544] hidden xl:inline" aria-hidden="true">
          /
        </span>

        <div className="relative min-w-0" ref={dropRef}>
          <button
            type="button"
            onClick={() => setDropdownOpen((v) => !v)}
            aria-expanded={dropdownOpen}
            aria-haspopup="listbox"
            className="h-8 flex items-center gap-1.5 px-2 rounded-[6px] hover:bg-[#161c25] text-left transition-colors cursor-pointer max-w-[210px] sm:max-w-[270px] xl:max-w-[300px]"
          >
            <h1 className="text-[14px] sm:text-[15px] font-semibold text-[#f3f6fa] tracking-[-0.01em] leading-tight truncate">
              {currentSession?.title || 'Spec 形式化工作台'}
            </h1>
            <ChevronDown className="w-3.5 h-3.5 text-[#8b97a8] shrink-0" />
          </button>

          {dropdownOpen && (
            <div
              role="listbox"
              className="absolute left-0 mt-1.5 w-80 bg-[#141a22] rounded-[8px] shadow-[0_14px_40px_rgba(0,0,0,0.5)] border border-[#283342] py-1.5 z-50"
            >
              <div className="px-3 py-1.5 text-[12px] font-medium text-[#93a0b2] flex items-center justify-between border-b border-[#222c38]">
                <span className="num">Spec 会话列表 ({sessions.length})</span>
                <button
                  type="button"
                  onClick={() => {
                    setDropdownOpen(false);
                    onOpenNewModal();
                  }}
                  className="text-[#38bdf8] hover:underline font-medium flex items-center gap-0.5 cursor-pointer"
                >
                  <Plus className="w-3.5 h-3.5" /> 新建
                </button>
              </div>
              <div className="max-h-72 overflow-y-auto divide-y divide-[#1d2530]">
                {sessions.map((s) => {
                  const active = s.id === currentSession?.id;
                  return (
                    <div
                      key={s.id}
                      role="option"
                      aria-selected={active}
                      onClick={() => {
                        setDropdownOpen(false);
                        onSelectSession(s.id);
                      }}
                      className={`px-3 py-2 flex items-center justify-between gap-2 cursor-pointer transition-colors ${
                        active ? 'bg-[#1c2532]' : 'hover:bg-[#18202b]'
                      }`}
                    >
                      <div className="min-w-0">
                        <div className="text-[13px] font-medium text-[#edf1f7] truncate flex items-center gap-1.5">
                          <span className="truncate">{s.title}</span>
                          {s.isDemo && (
                            <span className="text-[11px] px-1.5 py-0.5 rounded-[4px] bg-[#232d3b] text-[#d4a03a] shrink-0">
                              论文示例
                            </span>
                          )}
                        </div>
                        <div className="text-[12px] text-[#8b97a8] mt-0.5 flex items-center gap-2 num">
                          <span>{s.roundCount} 轮迭代</span>
                          <span>{s.mode === 'agent' ? 'Agent 协作' : 'LLM API'}</span>
                          {s.openIssues > 0 && (
                            <span className="text-[#fbbf24] font-medium">{s.openIssues} 待澄清</span>
                          )}
                        </div>
                      </div>
                      {!s.isDemo && (
                        <button
                          type="button"
                          aria-label={`删除 ${s.title}`}
                          onClick={(e) => {
                            e.stopPropagation();
                            onDeleteSession(s.id);
                          }}
                          className="p-1.5 text-[#8b97a8] hover:text-[#fb7185] rounded-[4px] hover:bg-[#2c1a20] cursor-pointer"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                        </button>
                      )}
                    </div>
                  );
                })}
              </div>
            </div>
          )}
        </div>
      </div>

      {/* Center: Integrated Case Iteration Stepper (eliminates separate timeline bar!) */}
      {currentSession && (
        <nav
          aria-label="迭代版本进度"
          className="hidden md:flex items-center gap-1 bg-[#12171f] border border-[#222c38] rounded-[6px] px-1.5 py-1 overflow-x-auto max-w-[460px]"
        >
          <button
            type="button"
            onClick={() => onSelectRound(-1)}
            className={`h-6 px-2 rounded-[4px] text-[12px] font-mono font-medium transition-colors cursor-pointer shrink-0 ${
              selectedRoundIndex === -1 && !showingProof
                ? 'bg-[#faf8f3] text-[#171614]'
                : 'text-[#93a0b2] hover:text-[#eef2f6]'
            }`}
          >
            N0 原稿
          </button>

          {rounds.map((r, idx) => {
            const isSel = selectedRoundIndex === idx && !showingProof;
            const isRev = Boolean(r.specAfter);
            return (
              <React.Fragment key={r.roundNumber}>
                <ChevronRight className="w-3 h-3 text-[#465366] shrink-0" aria-hidden="true" />
                <button
                  type="button"
                  onClick={() => onSelectRound(idx)}
                  className={`h-6 px-2 rounded-[4px] text-[12px] font-medium flex items-center gap-1.5 transition-colors cursor-pointer shrink-0 num ${
                    isSel
                      ? 'bg-[#1f2937] text-[#ffffff] ring-1 ring-[#38bdf8]/60'
                      : 'text-[#93a0b2] hover:text-[#eef2f6]'
                  }`}
                >
                  {isRev ? (
                    <CheckCircle2 className="w-3 h-3 text-[#34d399]" />
                  ) : (
                    <CircleDot className="w-3 h-3 text-[#fbbf24]" />
                  )}
                  <span>第{r.roundNumber}轮</span>
                  {isRev && <span className="text-[11px] font-mono text-[#34d399]">N{r.roundNumber}</span>}
                </button>
              </React.Fragment>
            );
          })}

          <ChevronRight className="w-3 h-3 text-[#465366] shrink-0" aria-hidden="true" />

          <button
            type="button"
            onClick={onSelectProof}
            className={`h-6 px-2 rounded-[4px] text-[12px] font-medium flex items-center gap-1 transition-colors cursor-pointer shrink-0 ${
              showingProof
                ? 'bg-[#123326] text-[#6ee7b7] ring-1 ring-[#34d399]/60'
                : proofOk
                  ? 'text-[#34d399] hover:bg-[#123326]/60'
                  : 'text-[#93a0b2] hover:text-[#eef2f6]'
            }`}
          >
            <ShieldCheck className="w-3 h-3" />
            <span>{proofOk ? '已定稿' : '定稿校验'}</span>
          </button>

          {isBusy && <Loader2 className="w-3.5 h-3.5 text-[#38bdf8] animate-spin ml-1 shrink-0" />}
        </nav>
      )}

      {/* Right: Instrument Controls */}
      <div className="hidden lg:flex items-center gap-2 shrink-0">
        {currentSession && (
          <div
            role="group"
            aria-label="驱动模式"
            className="h-7 flex items-center bg-[#12171f] border border-[#222c38] p-0.5 rounded-[6px] text-[12px]"
          >
            <button
              type="button"
              onClick={() => onToggleMode('api')}
              className={`h-6 px-2 rounded-[4px] flex items-center gap-1 font-medium cursor-pointer transition-colors ${
                currentSession.mode === 'api'
                  ? 'bg-[#222c38] text-[#ffffff]'
                  : 'text-[#8b97a8] hover:text-[#edf1f7]'
              }`}
            >
              <Sparkles className="w-3 h-3 text-[#38bdf8]" />
              <span>API</span>
            </button>
            <button
              type="button"
              onClick={() => onToggleMode('agent')}
              title={
                health?.activeAgent
                  ? `当前本地 Agent：${health.activeAgent.name}（${health.activeAgent.available ? '已就绪' : '未就绪'}）`
                  : '本地 Coding Agent 模式'
              }
              className={`h-6 px-2 rounded-[4px] flex items-center gap-1 font-medium cursor-pointer transition-colors ${
                currentSession.mode === 'agent'
                  ? 'bg-[#222c38] text-[#ffffff]'
                  : 'text-[#8b97a8] hover:text-[#edf1f7]'
              }`}
            >
              <Bot className="w-3 h-3 text-[#34d399]" />
              <span>
                {health?.activeAgent?.available && health.activeAgent.id !== 'manual'
                  ? `Agent · ${health.activeAgent.id}`
                  : 'Agent'}
              </span>
            </button>
          </div>
        )}

        {/* Lean 4 Hardware LED Status */}
        <button
          type="button"
          onClick={onRefreshHealth}
          aria-label="刷新 Lean 4 编译器状态"
          title={leanReady ? `Lean 4 已就绪: ${health.lean.binary}` : '检测 Lean 4 中'}
          className="h-7 flex items-center gap-1.5 px-2.5 rounded-[6px] bg-[#12171f] border border-[#222c38] hover:border-[#344254] text-[12px] font-mono text-[#cfd8e3] cursor-pointer num"
        >
          <span
            className={`w-2 h-2 rounded-full ${
              leanReady ? 'bg-[#34d399]' : 'bg-[#fbbf24]'
            }`}
          />
          <span>{leanReady ? `Lean ${health.lean.version}` : 'Lean…'}</span>
          <RefreshCw className="w-3 h-3 text-[#8b97a8]" />
        </button>

        <button
          type="button"
          onClick={onOpenSettings}
          aria-label="LLM API 设置"
          title="配置 LLM API Key / Base URL"
          className="h-7 w-7 flex items-center justify-center rounded-[6px] bg-[#12171f] border border-[#222c38] hover:border-[#344254] text-[#93a0b2] hover:text-[#ffffff] cursor-pointer"
        >
          <Settings className="w-3.5 h-3.5" />
        </button>

        <button
          type="button"
          onClick={onOpenNewModal}
          className="h-7 flex items-center gap-1 px-3 rounded-[6px] bg-[#faf8f3] hover:bg-[#ffffff] text-[#141413] text-[12px] font-semibold transition-colors cursor-pointer"
        >
          <Plus className="w-3.5 h-3.5" />
          <span>新建 Spec</span>
        </button>
      </div>

      {/* Mobile / Tablet Compact Controls */}
      <div className="flex lg:hidden items-center gap-1.5 shrink-0">
        <button
          type="button"
          onClick={onOpenNewModal}
          className="h-7 flex items-center gap-1 px-2.5 rounded-[6px] bg-[#faf8f3] text-[#141413] text-[12px] font-semibold cursor-pointer"
        >
          <Plus className="w-3.5 h-3.5" />
          <span>新建</span>
        </button>
        <button
          type="button"
          aria-label="打开工作台菜单"
          onClick={() => setMobileMenuOpen((v) => !v)}
          className="h-7 w-7 flex items-center justify-center rounded-[6px] border border-[#222c38] bg-[#12171f] text-[#edf1f7] cursor-pointer"
        >
          {mobileMenuOpen ? <X className="w-4 h-4" /> : <Menu className="w-4 h-4" />}
        </button>
      </div>

      {/* Mobile Drawer */}
      {mobileMenuOpen && (
        <div className="fixed inset-x-3 top-14 z-50 bg-[#141a22] border border-[#283342] rounded-[8px] shadow-[0_14px_40px_rgba(0,0,0,0.5)] p-4 space-y-3 lg:hidden text-[#edf1f7]">
          {currentSession && (
            <>
              <div className="space-y-1.5">
                <div className="text-[12px] text-[#93a0b2]">迭代版本</div>
                <div className="flex items-center gap-1.5 flex-wrap">
                  <button
                    type="button"
                    onClick={() => {
                      onSelectRound(-1);
                      setMobileMenuOpen(false);
                    }}
                    className="h-7 px-2.5 rounded-[4px] bg-[#222c38] text-[12px] font-mono cursor-pointer"
                  >
                    N0
                  </button>
                  {rounds.map((r, idx) => (
                    <button
                      key={r.roundNumber}
                      type="button"
                      onClick={() => {
                        onSelectRound(idx);
                        setMobileMenuOpen(false);
                      }}
                      className="h-7 px-2.5 rounded-[4px] bg-[#222c38] text-[12px] num cursor-pointer"
                    >
                      Round {r.roundNumber}
                    </button>
                  ))}
                  <button
                    type="button"
                    onClick={() => {
                      onSelectProof();
                      setMobileMenuOpen(false);
                    }}
                    className="h-7 px-2.5 rounded-[4px] bg-[#123326] text-[#6ee7b7] text-[12px] cursor-pointer"
                  >
                    一致性证明
                  </button>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-1.5 bg-[#0e1217] p-1 rounded-[6px]">
                <button
                  type="button"
                  onClick={() => {
                    onToggleMode('api');
                    setMobileMenuOpen(false);
                  }}
                  className={`h-8 rounded-[4px] text-[12px] font-medium cursor-pointer ${
                    currentSession.mode === 'api' ? 'bg-[#222c38] text-white' : 'text-[#8b97a8]'
                  }`}
                >
                  LLM API 模式
                </button>
                <button
                  type="button"
                  onClick={() => {
                    onToggleMode('agent');
                    setMobileMenuOpen(false);
                  }}
                  className={`h-8 rounded-[4px] text-[12px] font-medium cursor-pointer ${
                    currentSession.mode === 'agent' ? 'bg-[#222c38] text-white' : 'text-[#8b97a8]'
                  }`}
                >
                  Agent 协作模式
                </button>
              </div>
            </>
          )}

          <div className="flex items-center justify-between pt-2 border-t border-[#222c38]">
            <button
              type="button"
              onClick={onRefreshHealth}
              className="flex items-center gap-1.5 text-[12px] font-mono text-[#cfd8e3] cursor-pointer"
            >
              <span className={`w-2 h-2 rounded-full ${leanReady ? 'bg-[#34d399]' : 'bg-[#fbbf24]'}`} />
              <span>{leanReady ? `Lean ${health.lean.version}` : 'Lean 检测中'}</span>
            </button>
            <button
              type="button"
              onClick={() => {
                setMobileMenuOpen(false);
                onOpenSettings();
              }}
              className="h-8 px-3 rounded-[6px] border border-[#2e3a4b] bg-[#1a222c] text-[12px] font-medium text-white flex items-center gap-1.5 cursor-pointer"
            >
              <Settings className="w-3.5 h-3.5" /> API 设置
            </button>
          </div>
        </div>
      )}
    </header>
  );
}
