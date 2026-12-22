import React, { useState, useEffect } from 'react';
import { Eye, EyeOff, Play, Pause } from 'lucide-react';
import {
  JUDGE_FRAMES,
  LEAN_SCALE_LEVEL,
  LEAN_SCALE_TILT,
  PIXEL_ICONS,
  PixelSprite,
  PixelStepProgress,
  SPEC_DESK_NORMAL,
  SPEC_DESK_REVISING,
} from './PixelArt.jsx';

export const COURTROOM_ACTS = [
  { id: 'formalizing', label: '1 解析', title: '解析规格文档', icon: 'scroll' },
  { id: 'diagnosing', label: '2 查错', title: '查找歧义与冲突', icon: 'magnifier' },
  { id: 'waiting_answers', label: '3 提问', title: '向你确认意图', icon: 'gavel' },
  { id: 'revising', label: '4 改稿', title: '更新规格文档', icon: 'quill' },
  { id: 'finalized', label: '5 定稿', title: '一致性校验定稿', icon: 'seal' },
];

const ACT_LINES = {
  formalizing: {
    spec: '读取左侧 Spec，提取端口定义与行为约束…',
    walkToLean: '将条款转为右侧 Partial.lean 模型…',
    lean: '构造 admits : Cfg → Ctx → Obs → Bool 关系语义…',
    walkToSpec: '对照原文核查边界条件是否遗漏…',
  },
  diagnosing: {
    spec: '核对 Spec 原文中的模糊措辞与隐含假设…',
    walkToLean: '在有限输入域上执行最短见证搜索…',
    lean: '检测到候选解释分歧与未定义语义空洞',
    walkToSpec: '在左侧标出对应条款并整理澄清问题…',
  },
  waiting_answers: {
    podium: '诊断完成，请确认以下规格问题',
    progress: (ans, total) =>
      ans >= total && total > 0
        ? `已完成全部 ${ans}/${total} 项确认，可提交更新 Spec`
        : `已回答 ${ans}/${total} 项，请继续确认其余问题…`,
  },
  revising: {
    walkToSpec: '已收到确认，准备更新左侧 Spec…',
    writing: '正在根据确认结果修订 Spec 并同步 Lean 模型…',
  },
  proving: {
    walkToLean: '正在运行 Lean 4 一致性与精化证明…',
    balancing: '正在执行 #print axioms 检查，确认无 sorryAx…',
  },
  finalized: {
    stamp: 'Lean 4 内核验证通过（0 sorryAx），规格已冻结',
  },
  waiting_agent: {
    spec: '任务已生成，等待 Agent 提交 Lean 4 诊断结果…',
    lean: 'Agent 正在后台运行 Lean 4 编译与诊断…',
  },
};

function PixelThinkDots({ active, dark }) {
  const fill = dark ? '#38bdf8' : '#175c6e';
  return (
    <svg
      width="14"
      height="11"
      viewBox="0 0 9 7"
      shapeRendering="crispEdges"
      aria-hidden="true"
      className="inline-block mr-1.5 shrink-0"
    >
      <rect x="0" y="5" width="1" height="1" fill={fill} />
      <rect x="2" y="3" width="2" height="2" fill={fill} />
      <rect x="5" y={active ? '0' : '1'} width="3" height="3" fill={fill} />
    </svg>
  );
}

export function PixelJudge({
  session,
  leftPct = 44,
  answerProgress = { answered: 0, total: 0 },
  forcedAct = null,
  onClearForcedAct,
  onActButtonClick,
  onActiveActChange,
}) {
  const [collapsed, setCollapsed] = useState(false);
  // Theater playback mode when session is not actively running an API/Agent step
  // Defaults to false so finished sessions stay calm unless the user explicitly previews the demo flow
  const [theaterAutoPlay, setTheaterAutoPlay] = useState(false);
  const [manualAct, setManualAct] = useState(null); // null = auto cycle or live
  const [autoActIdx, setAutoActIdx] = useState(0);

  useEffect(() => {
    if (forcedAct) {
      setTheaterAutoPlay(false);
      setManualAct(forcedAct);
      onClearForcedAct?.();
    }
  }, [forcedAct, onClearForcedAct]);

  const [posX, setPosX] = useState(leftPct);
  const [facing, setFacing] = useState('right');
  const [pose, setPose] = useState('idle');
  const [thought, setThought] = useState('');
  const [carryingScroll, setCarryingScroll] = useState(false);
  const [floatingGlyph, setFloatingGlyph] = useState('');
  const [pokeActive, setPokeActive] = useState(false);

  const status = session?.status || 'idle';
  const latestRound = session?.rounds?.[session.rounds.length - 1];
  const openIssuesCount = (latestRound?.issues || []).filter((i) => i.status === 'open').length;

  const isLivePipelineStatus = [
    'formalizing',
    'diagnosing',
    'waiting_answers',
    'revising',
    'proving',
    'waiting_agent',
  ].includes(status);

  // Resolve which Act is currently playing on stage
  const activeAct = isLivePipelineStatus
    ? status
    : manualAct || (theaterAutoPlay ? COURTROOM_ACTS[autoActIdx].id : status === 'finalized' ? 'finalized' : 'formalizing');

  // Notify parent so SpecPane and RightPane can display synchronized pixel animations!
  useEffect(() => {
    onActiveActChange?.(collapsed ? null : activeAct);
  }, [activeAct, collapsed, onActiveActChange]);

  // Auto-cycle through all 5 acts (Act 1 & Act 2 get ~7.2s so all 3 segments / all 3 bugs play in full!)
  useEffect(() => {
    if (collapsed || isLivePipelineStatus || !theaterAutoPlay || manualAct) return;
    const dur = autoActIdx === 0 || autoActIdx === 1 ? 7200 : 4800;
    const timer = setTimeout(() => {
      setAutoActIdx((prev) => (prev + 1) % COURTROOM_ACTS.length);
    }, dur);
    return () => clearTimeout(timer);
  }, [collapsed, isLivePipelineStatus, theaterAutoPlay, manualAct, autoActIdx]);

  // React immediately when user answers questions during Act 3 (waiting_answers)
  useEffect(() => {
    if (activeAct !== 'waiting_answers') return;
    if (answerProgress.answered > 0) {
      setThought(ACT_LINES.waiting_answers.progress(answerProgress.answered, answerProgress.total));
      setPose('write2');
      setFloatingGlyph('+1');
      const t = setTimeout(() => {
        setPose('idle');
        setFloatingGlyph('');
      }, 650);
      return () => clearTimeout(t);
    }
  }, [answerProgress.answered, answerProgress.total, activeAct]);

  // Master Choreography Engine for all 5 Acts!
  useEffect(() => {
    if (collapsed || pokeActive) return;

    const specDeskX = Math.max(13, Math.min(24, leftPct * 0.42));
    const meridianX = Math.max(28, Math.min(66, leftPct));
    const leanBenchX = Math.max(63, Math.min(76, leftPct + (100 - leftPct) * 0.46));

    let tick = 0;

    // WAITING FOR EXTERNAL AGENT (Stand calmly at meridian — clearly paused, NOT pacing like live work!)
    if (activeAct === 'waiting_agent') {
      setCarryingScroll(false);
      setPosX(meridianX);
      setFacing('right');
      setFloatingGlyph('待命');
      setThought(ACT_LINES.waiting_agent.spec);

      const timer = setInterval(() => {
        tick++;
        setPose(tick % 10 === 0 ? 'blink' : 'idle');
      }, 360);

      return () => clearInterval(timer);
    }

    // ACT 1: FORMALIZING (Carries pixel Spec scroll back and forth across Light <-> Dark)
    if (activeAct === 'formalizing') {
      let cx = specDeskX;
      let phase = 'walkToLean';
      let wait = 0;
      setPosX(cx);
      setFacing('right');
      setCarryingScroll(true);
      setFloatingGlyph('λ');
      setThought(ACT_LINES.formalizing.walkToLean);

      const timer = setInterval(() => {
        tick++;
        if (phase === 'walkToLean') {
          cx += 1.9;
          setFacing('right');
          setCarryingScroll(true);
          setPose(tick % 2 === 0 ? 'walk1' : 'walk2');
          setFloatingGlyph('λ');
          if (cx >= leanBenchX) {
            cx = leanBenchX;
            phase = 'thinkLean';
            wait = 10;
            setCarryingScroll(false);
            setThought(
              activeAct === 'waiting_agent'
                ? ACT_LINES.waiting_agent.lean
                : ACT_LINES.formalizing.lean
            );
          }
          setPosX(cx);
        } else if (phase === 'thinkLean') {
          wait--;
          setPose(tick % 4 < 2 ? 'think1' : 'think2');
          setFloatingGlyph(tick % 4 < 2 ? '∀?' : '⊢');
          if (wait <= 0) {
            phase = 'walkToSpec';
            setThought(ACT_LINES.formalizing.walkToSpec);
          }
        } else if (phase === 'walkToSpec') {
          cx -= 1.9;
          setFacing('left');
          setCarryingScroll(false);
          setPose(tick % 2 === 0 ? 'walk1' : 'walk2');
          setFloatingGlyph('');
          if (cx <= specDeskX) {
            cx = specDeskX;
            phase = 'thinkSpec';
            wait = 9;
            setThought(ACT_LINES.formalizing.spec);
          }
          setPosX(cx);
        } else {
          wait--;
          setPose(tick % 4 < 2 ? 'flip1' : 'flip2');
          setFloatingGlyph('阅读');
          if (wait <= 0) {
            phase = 'walkToLean';
            setThought(ACT_LINES.formalizing.walkToLean);
          }
        }
      }, 145);

      return () => clearInterval(timer);
    }

    // ACT 2: DIAGNOSING (Equips 16-bit Pixel Magnifying Glass & hunts for Spec bugs!)
    if (activeAct === 'diagnosing') {
      let cx = meridianX;
      let phase = 'sweepRight';
      let wait = 0;
      setCarryingScroll(false);
      setPosX(cx);
      setThought(ACT_LINES.diagnosing.walkToLean);

      const timer = setInterval(() => {
        tick++;
        if (phase === 'sweepRight') {
          cx += 2.0;
          setFacing('right');
          setPose(tick % 2 === 0 ? 'walk1' : 'walk2');
          setFloatingGlyph('');
          if (cx >= leanBenchX) {
            cx = leanBenchX;
            phase = 'inspectLean';
            wait = 12;
            setThought(ACT_LINES.diagnosing.lean);
          }
          setPosX(cx);
        } else if (phase === 'inspectLean') {
          wait--;
          // Magnifying glass scanning -> sudden red/gold EUREKA alert!
          setPose(wait < 6 ? 'inspect2' : 'inspect1');
          setFloatingGlyph(wait < 6 ? '!' : 'S1≠S2');
          if (wait <= 0) {
            phase = 'sweepLeft';
            setThought(ACT_LINES.diagnosing.walkToSpec);
          }
        } else if (phase === 'sweepLeft') {
          cx -= 2.0;
          setFacing('left');
          setPose(tick % 2 === 0 ? 'walk1' : 'walk2');
          setFloatingGlyph('');
          if (cx <= specDeskX) {
            cx = specDeskX;
            phase = 'inspectSpec';
            wait = 10;
            setThought(ACT_LINES.diagnosing.spec);
          }
          setPosX(cx);
        } else {
          wait--;
          setPose(tick % 4 < 2 ? 'inspect1' : 'inspect2');
          setFloatingGlyph(tick % 4 < 2 ? '?' : '!');
          if (wait <= 0) {
            phase = 'sweepRight';
            setThought(ACT_LINES.diagnosing.walkToLean);
          }
        }
      }, 145);

      return () => clearInterval(timer);
    }

    // ACT 3: WAITING FOR ANSWERS (Marches to Brass Meridian Podium & Slams Gavel!)
    if (activeAct === 'waiting_answers') {
      setCarryingScroll(false);
      setPosX(meridianX);
      setFacing('right');
      setThought(
        answerProgress.answered > 0
          ? ACT_LINES.waiting_answers.progress(answerProgress.answered, answerProgress.total)
            : openIssuesCount > 0
              ? `发现 ${openIssuesCount} 处待确认问题，请查看并回复`
              : ACT_LINES.waiting_answers.podium
      );

      const timer = setInterval(() => {
        tick++;
        const m = tick % 12;
        if (m === 1 || m === 3) {
          setPose('gavelUp');
          setFloatingGlyph('Q?');
        } else if (m === 2 || m === 4) {
          setPose('gavelDown');
          setFloatingGlyph('待确认');
        } else if (m === 8) {
          setPose('blink');
          setFloatingGlyph('Q?');
        } else {
          setPose('idle');
          setFloatingGlyph('Q?');
        }
      }, 280);

      return () => clearInterval(timer);
    }

    // ACT 4: REVISING SPEC (Rushes to LEFT Spec Lectern & furiously writes with Pixel Feather Quill!)
    if (activeAct === 'revising') {
      let cx = meridianX;
      let arrived = false;
      setCarryingScroll(false);
      setPosX(cx);
      setFacing('left');
      setThought(ACT_LINES.revising.walkToSpec);

      const timer = setInterval(() => {
        tick++;
        if (!arrived) {
          cx -= 2.4;
          setFacing('left');
          setPose(tick % 2 === 0 ? 'walk1' : 'walk2');
          setFloatingGlyph('');
          if (cx <= specDeskX) {
            cx = specDeskX;
            arrived = true;
            setFacing('right');
            setThought(ACT_LINES.revising.writing);
          }
          setPosX(cx);
        } else {
          // Rapid joyful quill scribbling on the Spec scroll!
          setPose(tick % 2 === 0 ? 'write1' : 'write2');
          setFloatingGlyph(tick % 4 < 2 ? '+N₁' : '✎');
        }
      }, 170);

      return () => clearInterval(timer);
    }

    // ACT 5: PROVING / FINALIZED (Checks Lean 4 Balance Scale -> Slams Emerald Wax Seal!)
    if (activeAct === 'proving' || activeAct === 'finalized') {
      let cx = activeAct === 'proving' ? leanBenchX : meridianX;
      setCarryingScroll(false);
      setPosX(cx);
      setFacing('right');
      setThought(
        activeAct === 'proving' ? ACT_LINES.proving.balancing : ACT_LINES.finalized.stamp
      );

      const timer = setInterval(() => {
        tick++;
        if (activeAct === 'proving') {
          setPose(tick % 4 < 2 ? 'think1' : 'think2');
          setFloatingGlyph(tick % 4 < 2 ? '⊑' : '0 sorry');
        } else {
          const m = tick % 12;
          if (m === 1 || m === 2) {
            setPose('stampUp');
            setFloatingGlyph('S_C⊑S_T');
          } else if (m === 3 || m === 4) {
            setPose('stampDown');
            setFloatingGlyph('PASS!');
          } else if (m === 9) {
            setPose('blink');
            setFloatingGlyph('');
          } else {
            setPose('idle');
            setFloatingGlyph('');
          }
        }
      }, 300);

      return () => clearInterval(timer);
    }
  }, [activeAct, leftPct, collapsed, pokeActive, openIssuesCount, answerProgress.answered, answerProgress.total]);

  function handlePokeJudge() {
    setPokeActive(true);
    setThought('点击右侧 1~5 可预览各阶段示意动画，新建 Spec 后将按真实流程运行。');
    setPose('gavelUp');
    setFloatingGlyph('OK');
    setTimeout(() => setPose('gavelDown'), 180);
    setTimeout(() => {
      setPose('idle');
      setFloatingGlyph('');
      setPokeActive(false);
    }, 1100);
  }

  if (collapsed) {
    return (
      <div className="bg-[#0e1217] border-b border-[#1f2733] px-4 py-1 flex items-center justify-between gap-3 text-[12px] text-[#93a0b2] shrink-0">
        <span className="truncate">状态栏已收起 · {thought}</span>
        <button
          type="button"
          onClick={() => setCollapsed(false)}
          className="text-[#38bdf8] hover:underline font-medium flex items-center gap-1 shrink-0 cursor-pointer"
        >
          <Eye className="w-3.5 h-3.5" /> 展开
        </button>
      </div>
    );
  }

  const onDarkSide = posX >= leftPct;
  const isWalking = pose === 'walk1' || pose === 'walk2';
  const isPondering = pose === 'think1' || pose === 'think2' || pose === 'inspect1';
  const isRevisingAct = activeAct === 'revising';
  const isDiagnosingAct = activeAct === 'diagnosing';

  const liveDetail = isLivePipelineStatus
    ? session?.liveProgress?.detail || session?.statusMessage || ''
    : '';
  const displayedThought = liveDetail || thought;

  return (
    <div className="relative h-[96px] sm:h-[78px] border-b border-[#1d242e] overflow-hidden select-none shrink-0 flex">
      {/* LEFT HALF: Archival Vellum Hemisphere */}
      <div
        style={{ width: `${leftPct}%` }}
        className="hidden lg:block h-full bg-[#efefec] border-r-2 border-[#d4a03a] relative shrink-0"
      >
        <div className="absolute inset-x-0 bottom-0 h-2 bg-[#e4e3de] border-t border-[#d6d5ce]" />
        {/* Left Landmark: Spec Lectern (lights up with emerald ink sparks when revising!) */}
        <div className="absolute left-5 bottom-1.5 flex items-end gap-2 pointer-events-none">
          <div className={isRevisingAct ? 'animate-pulse' : ''}>
            <PixelSprite
              rows={isRevisingAct ? SPEC_DESK_REVISING : SPEC_DESK_NORMAL}
              scale={2.1}
            />
          </div>
          <div className="mb-0.5 flex flex-col">
            <span className="text-[12px] font-medium text-[#565550]">Spec 文档</span>
            {isRevisingAct && (
              <span className="text-[11px] font-mono text-[#15803d] font-semibold">
                修订中…
              </span>
            )}
          </div>
        </div>
      </div>

      {/* RIGHT HALF: Obsidian Lean 4 Instrument Hemisphere */}
      <div className="flex-1 h-full bg-[#10151c] relative min-w-0">
        <div className="absolute inset-x-0 bottom-0 h-2 bg-[#0a0d12] border-t border-[#1e2734]" />

        {/* Mobile caption line */}
        {displayedThought && (
          <div className="sm:hidden px-4 pt-1.5 pr-28 text-[12px] text-[#edf1f7] truncate pointer-events-none">
            {displayedThought}
          </div>
        )}

        {/* Right Landmark: Lean 4 Phosphor Balance Scale (safely cleared from 5-act controls) */}
        <div className="hidden xl:flex absolute right-[372px] bottom-1.5 items-end gap-2 pointer-events-none">
          <div className="mb-0.5 text-right">
            <div className="text-[12px] font-mono text-[#93a0b2]">形式化校验引擎</div>
            {isDiagnosingAct && (
              <div className="text-[11px] font-mono text-[#fda4af]">发现分歧</div>
            )}
          </div>
          <PixelSprite
            rows={isDiagnosingAct && pose === 'inspect2' ? LEAN_SCALE_TILT : LEAN_SCALE_LEVEL}
            scale={2.1}
          />
        </div>
      </div>

      {/* THE 5-ACT PIXEL JUDGE SPRITE (physically crossing Paper ↔ Obsidian!) */}
      <div
        style={{
          left: `${posX}%`,
          transition: isWalking ? 'left 145ms linear' : 'left 260ms ease-out',
        }}
        className="absolute bottom-1 -translate-x-1/2 z-10 flex items-end"
      >
        {/* Adaptive Dialogue Bubble */}
        {displayedThought && (
          <div
            className={`hidden sm:flex items-center absolute bottom-6 whitespace-nowrap max-w-[360px] px-3 py-1 rounded-[6px] border text-[12px] font-medium pointer-events-none transition-colors ${
              posX > 48 ? 'right-14' : 'left-14'
            } ${
              activeAct === 'finalized'
                ? 'bg-[#0f2e22] border-[#34d399] text-[#a7f3d0]'
                : activeAct === 'waiting_answers'
                  ? 'bg-[#2b200d] border-[#e5a93c] text-[#fde68a]'
                  : activeAct === 'revising'
                    ? 'bg-[#e5f4eb] border-[#15803d] text-[#14532d]'
                    : onDarkSide
                      ? 'bg-[#161e28] border-[#2d3b4e] text-[#eef2f6]'
                      : 'bg-[#f7f7f5] border-[#cfc8b8] text-[#161615]'
            }`}
          >
            {isPondering && <PixelThinkDots active={pose === 'think1' || pose === 'inspect1'} dark={onDarkSide} />}
            <span className="truncate">{displayedThought}</span>
          </div>
        )}

        {/* Tiny floating parchment scroll carried cleanly on the opposite side from the bubble */}
        {carryingScroll && (
          <div
            className={`absolute bottom-7 pointer-events-none animate-bounce ${
              posX > 48 ? '-right-5' : '-left-5'
            }`}
          >
            <PixelSprite rows={PIXEL_ICONS.scroll} scale={1.5} />
          </div>
        )}

        {/* Clickable Pixel Judge */}
          <button
          type="button"
          onClick={handlePokeJudge}
          aria-label="像素法官状态角色"
          title="点击查看状态提示"
          className="relative cursor-pointer focus-visible:outline-2 focus-visible:outline-[#38bdf8] rounded-[4px]"
        >
          {floatingGlyph && (
            <span
              aria-hidden="true"
              className={`hidden sm:block absolute -top-4 left-1/2 -translate-x-1/2 font-mono text-[11px] font-bold whitespace-nowrap pointer-events-none ${
                floatingGlyph === '!' || floatingGlyph === '待确认'
                  ? 'text-[#fb7185]'
                  : floatingGlyph === 'PASS!' || floatingGlyph === '+N₁'
                    ? 'text-[#34d399]'
                    : onDarkSide
                      ? 'text-[#38bdf8]'
                      : 'text-[#175c6e]'
              }`}
            >
              {floatingGlyph}
            </span>
          )}
          <div className={pose === 'walk1' ? '-translate-y-0.5 transition-transform' : ''}>
            <PixelSprite
              rows={JUDGE_FRAMES[pose] || JUDGE_FRAMES.idle}
              scale={2.2}
              flipX={facing === 'left'}
            />
          </div>
          <div
            className={`w-6 h-1 mx-auto -mt-0.5 rounded-full ${
              onDarkSide ? 'bg-[#38bdf8]/20' : 'bg-[#171614]/20'
            }`}
          />
        </button>
      </div>

      {/* Right-Side 5-Act Interactive Storyboard Controls */}
      <div className="absolute right-3 top-2 sm:top-1/2 sm:-translate-y-1/2 z-20 flex flex-col items-end gap-1">
        <div className="flex items-center gap-1">
          {isLivePipelineStatus ? (
            status === 'waiting_agent' ? (
              <span className="h-6 px-2 rounded-[4px] bg-[#2b200d] border border-[#d4a03a]/60 text-[11px] font-mono text-[#fde68a] flex items-center gap-1.5">
                <span className="w-1.5 h-1.5 rounded-full bg-[#fbbf24]" />
                <span>等待 Agent</span>
              </span>
            ) : (
              <span className="h-6 px-2 rounded-[4px] bg-[#0e2636] border border-[#38bdf8]/60 text-[11px] font-mono text-[#7dd3fc] flex items-center gap-1.5">
                <PixelStepProgress active color="#38bdf8" />
                <span>LIVE 运行中</span>
              </span>
            )
          ) : (
            <div className="flex items-center gap-1">
              {(theaterAutoPlay || manualAct) && (
                <span className="h-6 px-1.5 rounded-[4px] bg-[#1a222d] border border-[#2c3849] text-[10.5px] font-mono text-[#93a0b2] flex items-center">
                  示意预览
                </span>
              )}
              <button
                type="button"
                onClick={() => {
                  setManualAct(null);
                  setTheaterAutoPlay((v) => !v);
                }}
                className={`h-6 px-2 rounded-[4px] border text-[11.5px] font-medium flex items-center gap-1 cursor-pointer transition-colors ${
                  theaterAutoPlay && !manualAct
                    ? 'bg-[#f7f7f5] border-[#f7f7f5] text-[#141413]'
                    : 'bg-[#18202b] border-[#2d3949] text-[#edf1f7] hover:bg-[#222c38]'
                }`}
                title="仅用于示意预览 5 个阶段动画（运行新 Spec 时会自动切换为实时状态）"
              >
                {theaterAutoPlay && !manualAct ? (
                  <Pause className="w-3 h-3" />
                ) : (
                  <Play className="w-3 h-3" />
                )}
                <span>{theaterAutoPlay && !manualAct ? '停止示意' : '示意演示'}</span>
              </button>
            </div>
          )}

          <button
            type="button"
            onClick={() => setCollapsed(true)}
            aria-label="收起像素法官舞台"
            className="hidden sm:flex h-6 px-2 rounded-[4px] border border-[#242f3d] bg-[#141a22] hover:bg-[#1e2633] text-[11.5px] text-[#93a0b2] hover:text-[#edf1f7] items-center gap-1 cursor-pointer"
          >
            <EyeOff className="w-3 h-3" />
            <span>收起</span>
          </button>
        </div>

        {/* 5-Act Pill Switcher (click any act to preview that exact animation immediately!) */}
        <div className="hidden md:flex items-center gap-1 bg-[#0b0e13]/90 border border-[#1f2937] rounded-[5px] p-0.5">
          {COURTROOM_ACTS.map((act) => {
            const isCurrent =
              activeAct === act.id || (act.id === 'finalized' && activeAct === 'proving');
            return (
              <button
                key={act.id}
                type="button"
                disabled={isLivePipelineStatus}
                onClick={() => {
                  setTheaterAutoPlay(false);
                  setManualAct(act.id);
                  onActButtonClick?.(act.id);
                }}
                title={act.title}
                className={`h-6 px-2 rounded-[4px] text-[11px] font-mono flex items-center gap-1 transition-colors cursor-pointer disabled:cursor-default ${
                  isCurrent
                    ? 'bg-[#1f2c3d] text-[#ffffff] border border-[#38bdf8]/60'
                    : 'text-[#8b97a8] hover:text-[#edf1f7] border border-transparent'
                }`}
              >
                <PixelSprite rows={PIXEL_ICONS[act.icon]} scale={1.1} />
                <span>{act.label}</span>
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );
}
