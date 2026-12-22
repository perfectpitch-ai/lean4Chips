import React, { useState, useEffect, useCallback, useRef } from 'react';
import { api, subscribeSession } from './api.js';
import { HeaderBar } from './components/HeaderBar.jsx';
import { PixelJudge } from './components/PixelJudge.jsx';
import { PixelMeridianBridgeFX } from './components/PixelStageOverlays.jsx';
import { SpecPane } from './components/SpecPane.jsx';
import { RightPane } from './components/RightPane.jsx';
import { NewSpecModal, SettingsModal } from './components/Modals.jsx';
import { KraftQuestionModal } from './components/KraftQuestionModal.jsx';

export default function App() {
  const [health, setHealth] = useState(null);
  const [sessions, setSessions] = useState([]);
  const [currentSession, setCurrentSession] = useState(null);
  const [selectedRoundIndex, setSelectedRoundIndex] = useState(0);
  const [showingProof, setShowingProof] = useState(false);
  const [activeIssueId, setActiveIssueId] = useState(null);
  const [hoveredClause, setHoveredClause] = useState(null);
  const [mobilePane, setMobilePane] = useState('right');
  const [activeAct, setActiveAct] = useState('formalizing');
  const [answerProgress, setAnswerProgress] = useState({ answered: 0, total: 0 });
  const [translationStep, setTranslationStep] = useState(0);
  const [diagnoseStep, setDiagnoseStep] = useState(0);

  // Synchronized clause-by-clause translation step (0 -> 1 -> 2) during Act 1 (formalizing)
  useEffect(() => {
    if (activeAct !== 'formalizing') {
      setTranslationStep(0);
      return;
    }
    setTranslationStep(0);
    const timer = setInterval(() => {
      setTranslationStep((s) => (s + 1) % 3);
    }, 2400);
    return () => clearInterval(timer);
  }, [activeAct]);

  // Synchronized bug-by-bug red spotlight during Act 2 (diagnosing)
  const activeRoundForFx =
    currentSession?.rounds?.[selectedRoundIndex] ||
    currentSession?.rounds?.[Math.max(0, (currentSession?.rounds?.length || 1) - 1)] ||
    null;
  const diagnoseIssues = activeRoundForFx?.issues || [];

  useEffect(() => {
    if (activeAct !== 'diagnosing' || diagnoseIssues.length === 0) {
      setDiagnoseStep(0);
      return;
    }
    setDiagnoseStep(0);
    const timer = setInterval(() => {
      setDiagnoseStep((s) => (s + 1) % diagnoseIssues.length);
    }, 2300);
    return () => clearInterval(timer);
  }, [activeAct, diagnoseIssues.length]);

  const diagnoseFocusIssueId =
    activeAct === 'diagnosing' && diagnoseIssues.length > 0
      ? diagnoseIssues[diagnoseStep % diagnoseIssues.length]?.id || null
      : null;

  // Auto-unfurl the giant Kraft-Paper Court Inquiry Scroll whenever real session hits waiting_answers!
  const prevStatusRef = useRef(currentSession?.status);
  useEffect(() => {
    const st = currentSession?.status;
    if (st === 'waiting_answers' && prevStatusRef.current !== 'waiting_answers') {
      setKraftModalOpen(true);
    }
    prevStatusRef.current = st;
  }, [currentSession?.status]);

  const [newModalOpen, setNewModalOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [kraftModalOpen, setKraftModalOpen] = useState(false);
  const [forcedJudgeAct, setForcedJudgeAct] = useState(null);
  const [toast, setToast] = useState(null);

  const [leftPct, setLeftPct] = useState(44);
  const draggingRef = useRef(false);
  const splitRef = useRef(null);

  const showToast = useCallback((msg, type = 'info') => {
    setToast({ msg, type });
    setTimeout(() => setToast(null), 3200);
  }, []);

  const refreshHealth = useCallback(async () => {
    try {
      const h = await api.health();
      setHealth(h);
    } catch {
      // ignore
    }
  }, []);

  const refreshSessionsList = useCallback(async () => {
    const { sessions: list } = await api.listSessions();
    setSessions(list);
    return list;
  }, []);

  useEffect(() => {
    refreshHealth();
    refreshSessionsList().then(async (list) => {
      if (list.length > 0) {
        const { session } = await api.getSession(list[0].id);
        setCurrentSession(session);
        setSelectedRoundIndex(Math.max(0, (session.rounds?.length || 1) - 1));
      }
    });
  }, [refreshHealth, refreshSessionsList]);

  useEffect(() => {
    if (!currentSession?.id) return;
    const prevRoundCount = currentSession.rounds?.length || 0;
    const unsub = subscribeSession(
      currentSession.id,
      (updated) => {
        setCurrentSession((prev) => {
          const oldLen = prev?.rounds?.length || prevRoundCount;
          const newLen = updated.rounds?.length || 0;
          if (newLen > oldLen) {
            setSelectedRoundIndex(newLen - 1);
            setShowingProof(false);
          }
          if (prev?.status !== updated.status || oldLen !== newLen || prev?.title !== updated.title) {
            refreshSessionsList();
          }
          return updated;
        });
      },
      () => {
        refreshSessionsList();
      }
    );
    return unsub;
  }, [currentSession?.id, refreshSessionsList]);

  useEffect(() => {
    const onMove = (e) => {
      if (!draggingRef.current || !splitRef.current) return;
      const rect = splitRef.current.getBoundingClientRect();
      const pct = ((e.clientX - rect.left) / rect.width) * 100;
      setLeftPct(Math.max(28, Math.min(68, pct)));
    };
    const onUp = () => {
      draggingRef.current = false;
      document.body.style.cursor = '';
    };
    window.addEventListener('mousemove', onMove);
    window.addEventListener('mouseup', onUp);
    return () => {
      window.removeEventListener('mousemove', onMove);
      window.removeEventListener('mouseup', onUp);
    };
  }, []);

  async function handleSelectSession(id) {
    const { session } = await api.getSession(id);
    setCurrentSession(session);
    setSelectedRoundIndex(Math.max(0, (session.rounds?.length || 1) - 1));
    setShowingProof(false);
    setActiveIssueId(null);
  }

  async function handleDeleteSession(id) {
    await api.deleteSession(id);
    const list = await refreshSessionsList();
    if (currentSession?.id === id) {
      if (list.length > 0) {
        await handleSelectSession(list[0].id);
      } else {
        setCurrentSession(null);
      }
    }
    showToast('已删除会话');
  }

  async function handleToggleMode(mode) {
    if (!currentSession || currentSession.mode === mode) return;
    const { session } = await api.patchSession(currentSession.id, { mode });
    setCurrentSession(session);
    showToast(mode === 'agent' ? '已切换为 Agent 协作模式' : '已切换为 LLM API 自动模式');
  }

  async function handleSaveSpecEdit(newSpec) {
    if (!currentSession) return;
    const { session } = await api.patchSession(currentSession.id, { currentSpec: newSpec });
    setCurrentSession(session);
    showToast('已保存 Spec 修改');
  }

  async function handleStartRound() {
    if (!currentSession) return;
    try {
      const { session } = await api.startRound(currentSession.id);
      setCurrentSession(session);
      setShowingProof(false);
    } catch (err) {
      showToast(err.message, 'error');
    }
  }

  async function handleCancelTask() {
    if (!currentSession) return;
    try {
      const { session } = await api.cancelSession(currentSession.id);
      setCurrentSession(session);
      showToast('已停止当前任务');
    } catch (err) {
      showToast(err.message, 'error');
    }
  }

  async function handleSubmitAnswers(answers, autoNextRound) {
    if (!currentSession) return;
    try {
      const { session } = await api.submitAnswers(currentSession.id, answers, autoNextRound);
      setCurrentSession(session);
      showToast(
        session.mode === 'agent'
          ? '回答已保存，请告知 Agent 继续迭代修订'
          : '已提交回答，正在修订 Spec 并重新验证'
      );
    } catch (err) {
      showToast(err.message, 'error');
    }
  }

  async function handleRunProve() {
    if (!currentSession) return;
    try {
      const { session } = await api.runProve(currentSession.id);
      setCurrentSession(session);
      setShowingProof(true);
    } catch (err) {
      showToast(err.message, 'error');
    }
  }

  return (
    <div className="h-screen flex flex-col overflow-hidden bg-[#0a0d11]">
      {/* Single Sleek Instrument Top Rail (Header + Integrated Version Stepper) */}
      <HeaderBar
        sessions={sessions}
        currentSession={currentSession}
        health={health}
        selectedRoundIndex={selectedRoundIndex}
        showingProof={showingProof}
        onSelectSession={handleSelectSession}
        onSelectRound={(idx) => {
          setSelectedRoundIndex(idx);
          setShowingProof(false);
          setActiveIssueId(null);
        }}
        onSelectProof={() => setShowingProof(true)}
        onOpenNewModal={() => setNewModalOpen(true)}
        onOpenSettings={() => setSettingsOpen(true)}
        onToggleMode={handleToggleMode}
        onDeleteSession={handleDeleteSession}
        onRefreshHealth={refreshHealth}
      />

      {/* Split-World 5-Act Pixel Judge Courtroom Bridge */}
      <PixelJudge
        session={currentSession}
        leftPct={leftPct}
        answerProgress={answerProgress}
        forcedAct={forcedJudgeAct}
        onClearForcedAct={() => setForcedJudgeAct(null)}
        onActButtonClick={(actId) => {
          if (actId === 'waiting_answers') {
            setKraftModalOpen(true);
          } else {
            setKraftModalOpen(false);
          }
        }}
        onActiveActChange={setActiveAct}
      />

      {/* Mobile / Tablet Pane Switcher (< 1024px) */}
      <div className="lg:hidden px-3 py-2 bg-[#0b0e12] border-b border-[#1d242e] shrink-0">
        <div className="grid grid-cols-2 gap-1 bg-[#141a22] p-1 rounded-[6px]">
          <button
            type="button"
            onClick={() => setMobilePane('left')}
            className={`h-8 rounded-[4px] text-[12.5px] font-semibold cursor-pointer transition-colors ${
              mobilePane === 'left'
                ? 'bg-[#faf8f3] text-[#171614]'
                : 'text-[#8b97a8]'
            }`}
          >
            Spec 文档
          </button>
          <button
            type="button"
            onClick={() => setMobilePane('right')}
            className={`h-8 rounded-[4px] text-[12.5px] font-semibold cursor-pointer transition-colors ${
              mobilePane === 'right'
                ? 'bg-[#222c38] text-[#ffffff]'
                : 'text-[#8b97a8]'
            }`}
          >
            Lean 4 诊断
          </button>
        </div>
      </div>

      {/* Desktop Full-Bleed Architectural Diptych: Warm Paper Folio | Brass Meridian | Obsidian Oscilloscope */}
      <main ref={splitRef} className="hidden lg:flex flex-1 min-h-0 overflow-hidden relative">
        <PixelMeridianBridgeFX activeAct={activeAct} leftPct={leftPct} />
        <div style={{ width: `${leftPct}%` }} className="h-full min-w-0 shrink-0">
          <SpecPane
            session={currentSession}
            selectedRoundIndex={selectedRoundIndex}
            showingProof={showingProof}
            activeIssueId={diagnoseFocusIssueId || activeIssueId}
            hoveredClause={hoveredClause}
            onHoverClause={setHoveredClause}
            activeAct={activeAct}
            translationStep={translationStep}
            diagnoseFocusIssueId={diagnoseFocusIssueId}
            kraftModalOpen={kraftModalOpen}
            onOpenKraftModal={() => setKraftModalOpen(true)}
            onSelectIssue={setActiveIssueId}
            onSaveSpecEdit={handleSaveSpecEdit}
          />
        </div>

        {/* Draggable Brass Courtroom Meridian Divider */}
        <div
          role="separator"
          aria-orientation="vertical"
          aria-label="拖动调整左右分栏比例"
          onMouseDown={() => {
            draggingRef.current = true;
            document.body.style.cursor = 'col-resize';
          }}
          className="w-[3px] bg-[#d4a03a]/70 hover:bg-[#38bdf8] cursor-col-resize transition-colors shrink-0 relative group"
          title="拖动调整纸面 Spec 与 Lean 4 比例"
        />

        <div className="flex-1 h-full min-w-0">
          <RightPane
            session={currentSession}
            selectedRoundIndex={selectedRoundIndex}
            showingProof={showingProof}
            onSetShowingProof={setShowingProof}
            activeIssueId={diagnoseFocusIssueId || activeIssueId}
            hoveredClause={hoveredClause}
            activeAct={activeAct}
            translationStep={translationStep}
            diagnoseFocusIssueId={diagnoseFocusIssueId}
            kraftModalOpen={kraftModalOpen}
            onOpenKraftModal={() => setKraftModalOpen(true)}
            onSelectIssue={setActiveIssueId}
            onAnswerProgressChange={setAnswerProgress}
            onStartRound={handleStartRound}
            onCancelTask={handleCancelTask}
            onSubmitAnswers={handleSubmitAnswers}
            onRunProve={handleRunProve}
            onOpenSettings={() => setSettingsOpen(true)}
            onSwitchToApiMode={async () => {
              await handleToggleMode('api');
              if (!health?.llmConfigured) {
                setSettingsOpen(true);
              } else {
                await handleStartRound();
              }
            }}
          />
        </div>
      </main>

      {/* Mobile / Tablet Single Hemisphere */}
      <main className="flex lg:hidden flex-1 min-h-0 overflow-hidden">
        <div className="w-full h-full min-w-0">
          {mobilePane === 'left' ? (
            <SpecPane
              session={currentSession}
              selectedRoundIndex={selectedRoundIndex}
              showingProof={showingProof}
              activeIssueId={diagnoseFocusIssueId || activeIssueId}
              activeAct={activeAct}
              translationStep={translationStep}
              diagnoseFocusIssueId={diagnoseFocusIssueId}
              onSelectIssue={(id) => {
                setActiveIssueId(id);
                setMobilePane('right');
              }}
              onSaveSpecEdit={handleSaveSpecEdit}
            />
          ) : (
            <RightPane
              session={currentSession}
              selectedRoundIndex={selectedRoundIndex}
              showingProof={showingProof}
              onSetShowingProof={setShowingProof}
              activeIssueId={diagnoseFocusIssueId || activeIssueId}
              activeAct={activeAct}
              translationStep={translationStep}
              diagnoseFocusIssueId={diagnoseFocusIssueId}
              onSelectIssue={setActiveIssueId}
              onAnswerProgressChange={setAnswerProgress}
              onStartRound={handleStartRound}
              onCancelTask={handleCancelTask}
              onSubmitAnswers={handleSubmitAnswers}
              onRunProve={handleRunProve}
              onOpenSettings={() => setSettingsOpen(true)}
              onSwitchToApiMode={async () => {
                await handleToggleMode('api');
                if (!health?.llmConfigured) {
                  setSettingsOpen(true);
                } else {
                  await handleStartRound();
                }
              }}
            />
          )}
        </div>
      </main>

      <NewSpecModal
        open={newModalOpen}
        defaultMode={
          currentSession?.mode ||
          (health?.activeAgent?.available ? 'agent' : health?.llmConfigured ? 'api' : 'agent')
        }
        onClose={() => setNewModalOpen(false)}
        onCreated={async (session) => {
          await refreshSessionsList();
          setCurrentSession(session);
          setSelectedRoundIndex(0);
          setShowingProof(false);
          showToast(`已创建会话：${session.title}`);
        }}
      />

      <SettingsModal
        open={settingsOpen}
        onClose={() => setSettingsOpen(false)}
        onSaved={() => {
          refreshHealth();
          showToast('LLM API 配置已保存');
        }}
      />

      {/* Giant 16-bit Kraft-Paper Court Inquiry Scroll Modal (Act 3: 发问) */}
      <KraftQuestionModal
        open={kraftModalOpen}
        round={activeRoundForFx}
        session={currentSession}
        onClose={() => setKraftModalOpen(false)}
        onSubmitAnswers={handleSubmitAnswers}
        onDemoProceedToRevise={() => {
          setKraftModalOpen(false);
          setForcedJudgeAct('revising');
          showToast('已确认，正在预览 Spec 修订动画');
        }}
        onAnswerProgressChange={setAnswerProgress}
      />

      {toast && (
        <div
          role="status"
          aria-live="polite"
          className={`fixed bottom-4 right-4 z-50 px-4 py-2.5 rounded-[6px] shadow-[0_10px_30px_rgba(0,0,0,0.45)] text-[13px] font-medium border ${
            toast.type === 'error'
              ? 'bg-[#361520] text-[#fda4af] border-[#702438]'
              : 'bg-[#141a22] text-[#faf8f3] border-[#344254]'
          }`}
        >
          {toast.msg}
        </div>
      )}
    </div>
  );
}
