import React, { useState, useEffect, useRef } from 'react';
import { Bot, CheckCircle2, Code2, Eye, FileText, Loader2, RefreshCw, Sparkles, Terminal, Upload, X, XCircle } from 'lucide-react';
import { api } from '../api.js';
import { MarkdownLatexPreview } from '../utils/mathRenderer.jsx';

const SAMPLE_SPECS = [
  {
    name: '同步 FIFO 队列（含边界与矛盾）',
    title: 'Sync FIFO Buffer (8x32-bit)',
    spec: `# Synchronous FIFO Buffer (8 × 32-bit)

## Interface
- \`clk\`: Rising-edge system clock
- \`rst_n\`: Active-low reset
- \`wr_en\`: Write enable
- \`wr_data[31:0]\`: Input write data
- \`rd_en\`: Read enable
- \`rd_data[31:0]\`: Output read data
- \`full\`: High when FIFO is full (8 entries)
- \`empty\`: High when FIFO is empty (0 entries)

## Functional Requirements
1. Store up to 8 entries of 32-bit words in FIFO order.
2. When \`wr_en\` is high and FIFO is not full, write \`wr_data\` into the queue.
3. When \`rd_en\` is high and FIFO is not empty, output the oldest entry on \`rd_data\`.
4. Requirement A: When \`full\` is high, ignore all write operations.
5. Requirement B: Support simultaneous read and write in the same cycle without losing data.`,
  },
  {
    name: 'UART TX 发送器（含时序歧义）',
    title: 'UART TX Controller (8N1)',
    spec: `# UART Transmitter (8N1)

## Interface
- \`clk\`, \`rst\`: Clock and reset
- \`tx_start\`: Request to transmit \`tx_data\`
- \`tx_data[7:0]\`: Byte to send
- \`tx_busy\`: High while transmitting
- \`tx_out\`: Serial output line

## Functional Behavior
1. Idle state drives \`tx_out = 1\`.
2. When \`tx_start\` is asserted, transmit 1 start bit (0), 8 data bits, and 1 stop bit (1).
3. Each bit lasts \`BAUD_DIV\` clock cycles.
4. Assert \`tx_busy\` during transmission and clear it when transmission finishes.`,
  },
];

export function NewSpecModal({ open, defaultMode = 'api', onClose, onCreated }) {
  const [title, setTitle] = useState('');
  const [spec, setSpec] = useState('');
  const [mode, setMode] = useState(defaultMode);
  const [autoStart, setAutoStart] = useState(true);
  const [loading, setLoading] = useState(false);
  const [parsingFile, setParsingFile] = useState(false);
  const [uploadedInfo, setUploadedInfo] = useState(null);
  const [uploadedAssets, setUploadedAssets] = useState([]);
  const [dragOver, setDragOver] = useState(false);
  const [bodyTab, setBodyTab] = useState('edit'); // 'edit' | 'preview'
  const [error, setError] = useState('');
  const fileRef = useRef(null);

  useEffect(() => {
    if (open) {
      setMode(defaultMode);
      setError('');
      setUploadedInfo(null);
      setUploadedAssets([]);
      setDragOver(false);
      setBodyTab('edit');
    }
  }, [open, defaultMode]);

  if (!open) return null;

  async function processUploadedFile(f) {
    if (!f) return;
    setParsingFile(true);
    setError('');
    try {
      const res = await api.parseSpecFile(f);
      setSpec(res.text || '');
      setUploadedAssets(Array.isArray(res.assets) ? res.assets : []);
      if (!title.trim() && res.title) setTitle(res.title);
      setUploadedInfo({
        name: f.name,
        pages: res.meta?.pages,
        chars: res.meta?.chars || (res.text || '').length,
        imageCount: res.meta?.imageCount || (res.assets || []).length,
      });
      setBodyTab('preview');
    } catch (err) {
      setError(err.message || '解析文档失败');
    } finally {
      setParsingFile(false);
    }
  }

  function handleFile(e) {
    const f = e.target.files?.[0];
    e.target.value = '';
    processUploadedFile(f);
  }

  function handleDrop(e) {
    e.preventDefault();
    setDragOver(false);
    const f = e.dataTransfer?.files?.[0];
    if (f) processUploadedFile(f);
  }

  async function handleSubmit(e) {
    e.preventDefault();
    if (!spec.trim()) {
      setError('请粘贴或上传自然语言硬件 Spec');
      return;
    }
    setLoading(true);
    setError('');
    try {
      const { session } = await api.createSession({
        title: title.trim() || undefined,
        spec: spec.trim(),
        mode,
        autoStart,
        assets: uploadedAssets,
      });
      setTitle('');
      setSpec('');
      setUploadedAssets([]);
      onCreated(session);
      onClose();
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  }

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="new-spec-title"
      className="fixed inset-0 z-50 bg-black/65 flex items-center justify-center p-4"
    >
      <div className="bg-[#12171f] text-[#edf1f7] rounded-[10px] shadow-[0_24px_64px_rgba(0,0,0,0.6)] border border-[#283445] w-full max-w-2xl overflow-hidden">
        <div className="px-6 py-4 border-b border-[#202a37] flex items-center justify-between">
          <div>
            <h2 id="new-spec-title" className="text-[16px] font-semibold text-white">
              上传或粘贴你的硬件规格文档 (Spec)
            </h2>
            <p className="text-[12px] text-[#8b97a8] mt-0.5">
              直接拖入 PDF / Word (.docx) / Markdown / TXT 文档，或粘贴文本，立即开始检查歧义、遗漏与冲突
            </p>
          </div>
          <button
            type="button"
            aria-label="关闭弹窗"
            onClick={onClose}
            className="h-8 w-8 flex items-center justify-center rounded-[6px] text-[#8b97a8] hover:text-white hover:bg-[#1e2734] cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="p-6 space-y-4">
          {/* Prominent Drag-and-Drop Document Upload Zone */}
          <input
            ref={fileRef}
            type="file"
            accept=".pdf,.docx,.md,.txt,.spec,.rst"
            onChange={handleFile}
            className="hidden"
          />
          <div
            onClick={() => !parsingFile && fileRef.current?.click()}
            onDragOver={(e) => {
              e.preventDefault();
              setDragOver(true);
            }}
            onDragLeave={() => setDragOver(false)}
            onDrop={handleDrop}
            role="button"
            tabIndex={0}
            onKeyDown={(e) => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                fileRef.current?.click();
              }
            }}
            className={`rounded-[8px] border-2 border-dashed px-5 py-4 transition-colors cursor-pointer flex items-center justify-between gap-4 flex-wrap ${
              dragOver
                ? 'border-[#38bdf8] bg-[#10283a]'
                : uploadedInfo
                  ? 'border-[#34d399]/60 bg-[#0e221b]'
                  : 'border-[#2c3a4d] bg-[#0d1219] hover:border-[#38bdf8]/70 hover:bg-[#111924]'
            }`}
          >
            <div className="flex items-center gap-3 min-w-0">
              <div
                className={`w-10 h-10 rounded-[7px] flex items-center justify-center shrink-0 ${
                  uploadedInfo ? 'bg-[#123628] text-[#34d399]' : 'bg-[#15202e] text-[#38bdf8]'
                }`}
              >
                {parsingFile ? (
                  <Loader2 className="w-5 h-5 animate-spin" />
                ) : uploadedInfo ? (
                  <FileText className="w-5 h-5" />
                ) : (
                  <Upload className="w-5 h-5" />
                )}
              </div>
              <div className="min-w-0">
                {parsingFile ? (
                  <div className="text-[13.5px] font-semibold text-[#e0f2fe]">
                    正在解析文档内容…
                  </div>
                ) : uploadedInfo ? (
                  <>
                    <div className="text-[13.5px] font-semibold text-[#a7f3d0] truncate">
                      已导入：{uploadedInfo.name}
                    </div>
                    <div className="text-[12px] text-[#6ee7b7]/90">
                      {uploadedInfo.pages ? `共 ${uploadedInfo.pages} 页 · ` : ''}
                      {uploadedInfo.imageCount ? `已提取 ${uploadedInfo.imageCount} 张配图/波形 · ` : ''}
                      已提取 {uploadedInfo.chars.toLocaleString()} 字（可点击重新上传）
                    </div>
                  </>
                ) : (
                  <>
                    <div className="text-[13.5px] font-semibold text-[#f3f6fa]">
                      点击选择或直接拖入你的 Spec 文档
                    </div>
                    <div className="text-[12px] text-[#8b97a8] mt-0.5">
                      支持 <span className="text-[#cbd5e1] font-medium">PDF</span> ·{' '}
                      <span className="text-[#cbd5e1] font-medium">Word (.docx)</span> ·{' '}
                      <span className="text-[#cbd5e1] font-medium">Markdown (.md)</span> ·{' '}
                      <span className="text-[#cbd5e1] font-medium">TXT</span>
                    </div>
                  </>
                )}
              </div>
            </div>
            <span className="h-8 px-3 rounded-[5px] bg-[#1a2433] border border-[#2f4056] text-[12px] font-medium text-[#edf1f7] flex items-center gap-1.5 shrink-0">
              <Upload className="w-3.5 h-3.5 text-[#38bdf8]" />
              <span>{uploadedInfo ? '更换文档' : '选择文件'}</span>
            </span>
          </div>

          {/* Optional Built-in Sample Quick-Fill */}
          <div className="flex items-center gap-1.5 flex-wrap">
            <span className="text-[12px] text-[#8b97a8]">想先试用？一键填入样例：</span>
            {SAMPLE_SPECS.map((s, idx) => (
              <button
                key={idx}
                type="button"
                onClick={() => {
                  setTitle(s.title);
                  setSpec(s.spec);
                  setUploadedInfo(null);
                }}
                className="h-6 text-[11.5px] px-2.5 rounded-[4px] bg-[#18202c] hover:bg-[#222d3d] text-[#cbd5e1] border border-[#293546] cursor-pointer"
              >
                {s.name}
              </button>
            ))}
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div>
              <label htmlFor="new-spec-name" className="block text-[12.5px] font-medium text-[#cfd8e3] mb-1.5">
                文档 / 模块名称（可选，上传后自动填）
              </label>
              <input
                id="new-spec-name"
                type="text"
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder="例如：AXI-Lite Slave Controller"
                className="w-full h-9 px-3 rounded-[5px] border border-[#2a3647] bg-[#0b0e12] text-[13px] text-white"
              />
            </div>

            <div>
              <span className="block text-[12.5px] font-medium text-[#cfd8e3] mb-1.5">执行方式</span>
              <div className="h-9 grid grid-cols-2 gap-1 bg-[#0b0e12] border border-[#222c38] p-1 rounded-[5px]">
                <button
                  type="button"
                  onClick={() => setMode('agent')}
                  className={`rounded-[4px] text-[12px] font-medium flex items-center justify-center gap-1.5 cursor-pointer ${
                    mode === 'agent' ? 'bg-[#222e3e] text-white' : 'text-[#8b97a8]'
                  }`}
                >
                  <Bot className="w-3.5 h-3.5 text-[#34d399]" /> 本地 Agent
                </button>
                <button
                  type="button"
                  onClick={() => setMode('api')}
                  className={`rounded-[4px] text-[12px] font-medium flex items-center justify-center gap-1.5 cursor-pointer ${
                    mode === 'api' ? 'bg-[#222e3e] text-white' : 'text-[#8b97a8]'
                  }`}
                >
                  <Sparkles className="w-3.5 h-3.5 text-[#38bdf8]" /> LLM API
                </button>
              </div>
            </div>
          </div>

          <div>
            <div className="flex items-center justify-between gap-2 mb-1.5 flex-wrap">
              <label htmlFor="new-spec-body" className="block text-[12.5px] font-medium text-[#cfd8e3]">
                规格文档正文（支持 Markdown 表格与 LaTeX 公式 `$...$` / `$$...$$`）
              </label>
              <div className="flex items-center gap-1 bg-[#0b0e12] border border-[#222c38] p-0.5 rounded-[5px] text-[11.5px]">
                <button
                  type="button"
                  onClick={() => setBodyTab('edit')}
                  className={`h-6 px-2.5 rounded-[4px] flex items-center gap-1 cursor-pointer transition-colors ${
                    bodyTab === 'edit'
                      ? 'bg-[#222e3e] text-white font-medium'
                      : 'text-[#8b97a8] hover:text-[#edf1f7]'
                  }`}
                >
                  <Code2 className="w-3 h-3" />
                  <span>编辑源码</span>
                </button>
                <button
                  type="button"
                  onClick={() => setBodyTab('preview')}
                  className={`h-6 px-2.5 rounded-[4px] flex items-center gap-1 cursor-pointer transition-colors ${
                    bodyTab === 'preview'
                      ? 'bg-[#222e3e] text-white font-medium'
                      : 'text-[#8b97a8] hover:text-[#edf1f7]'
                  }`}
                >
                  <Eye className="w-3 h-3 text-[#38bdf8]" />
                  <span>渲染预览</span>
                </button>
              </div>
            </div>

            {bodyTab === 'edit' ? (
              <textarea
                id="new-spec-body"
                rows={8}
                value={spec}
                onChange={(e) => setSpec(e.target.value)}
                placeholder="上传上方 PDF / Word / Markdown 文档后会自动填入，或在此直接粘贴（支持 Markdown 与 LaTeX 公式）…"
                className="w-full p-3 rounded-[6px] border border-[#2a3647] bg-[#0b0e12] font-mono text-[12.5px] leading-6 text-[#f3f6fa] resize-y"
              />
            ) : (
              <div className="w-full min-h-[210px] max-h-[280px] overflow-y-auto scope-scroll p-4 rounded-[6px] border border-[#2a3647] bg-[#0b0e12]">
                <MarkdownLatexPreview text={spec} dark />
              </div>
            )}
          </div>

          <div className="flex items-center justify-between gap-2 flex-wrap">
            <label className="flex items-center gap-2 text-[13px] text-[#93a0b2] cursor-pointer">
              <input
                type="checkbox"
                checked={autoStart}
                onChange={(e) => setAutoStart(e.target.checked)}
                className="rounded border-[#344254] accent-[#38bdf8]"
              />
              <span>创建后立即开始检查规格问题</span>
            </label>

            {error && <span className="text-[12px] text-[#fda4af] font-medium">{error}</span>}
          </div>

          <div className="flex items-center justify-end gap-2 pt-3 border-t border-[#202a37]">
            <button
              type="button"
              onClick={onClose}
              className="h-9 px-3.5 rounded-[5px] border border-[#2a3647] bg-[#151c26] text-[13px] font-medium text-[#cfd8e3] hover:bg-[#1f2937] cursor-pointer"
            >
              取消
            </button>
            <button
              type="submit"
              disabled={loading}
              className="h-9 px-4 rounded-[5px] bg-[#faf8f3] hover:bg-white text-[#141413] text-[13px] font-semibold flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
            >
              {loading && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
              <span>创建并开始</span>
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

const API_PRESETS = [
  { label: 'OpenAI', baseUrl: 'https://api.openai.com/v1', model: 'gpt-4o' },
  { label: 'DeepSeek', baseUrl: 'https://api.deepseek.com/v1', model: 'deepseek-chat' },
  { label: 'OpenRouter', baseUrl: 'https://openrouter.ai/api/v1', model: 'anthropic/claude-3.7-sonnet' },
  {
    label: 'Gemini (OpenAI兼容)',
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    model: 'gemini-2.5-pro',
  },
  { label: '本地 Ollama', baseUrl: 'http://127.0.0.1:11434/v1', model: 'qwen2.5-coder:32b' },
];

export function SettingsModal({ open, onClose, onSaved }) {
  const [tab, setTab] = useState('agent');
  // LLM API state
  const [baseUrl, setBaseUrl] = useState('https://api.openai.com/v1');
  const [apiKey, setApiKey] = useState('');
  const [model, setModel] = useState('gpt-4o');
  const [temperature, setTemperature] = useState(0.2);
  // Local Coding Agent CLI state
  const [agentProvider, setAgentProvider] = useState('auto');
  const [agentBinaryPath, setAgentBinaryPath] = useState('');
  const [agentModel, setAgentModel] = useState('');
  const [agentCustomCmd, setAgentCustomCmd] = useState('');
  const [agentExtraArgs, setAgentExtraArgs] = useState('');
  const [detectedAgents, setDetectedAgents] = useState([]);
  const [refreshingAgents, setRefreshingAgents] = useState(false);

  const [saving, setSaving] = useState(false);
  const [testing, setTesting] = useState(false);
  const [testResult, setTestResult] = useState(null);

  useEffect(() => {
    if (!open) return;
    setTestResult(null);
    api.getConfig().then((cfg) => {
      setBaseUrl(cfg.baseUrl || 'https://api.openai.com/v1');
      setModel(cfg.model || 'gpt-4o');
      setTemperature(typeof cfg.temperature === 'number' ? cfg.temperature : 0.2);
      setApiKey(cfg.apiKeyMasked || '');
      setAgentProvider(cfg.agent?.provider || 'auto');
      setAgentBinaryPath(cfg.agent?.binaryPath || '');
      setAgentModel(cfg.agent?.model || '');
      setAgentCustomCmd(cfg.agent?.customCommand || '');
      setAgentExtraArgs(cfg.agent?.extraArgs || '');
      setDetectedAgents(cfg.agents || []);
    });
  }, [open]);

  if (!open) return null;

  async function handleRefreshAgents() {
    setRefreshingAgents(true);
    try {
      const res = await api.getAgents();
      setDetectedAgents(res.agents || []);
    } finally {
      setRefreshingAgents(false);
    }
  }

  async function handleSave(e) {
    e.preventDefault();
    setSaving(true);
    try {
      await api.saveConfig({
        baseUrl,
        apiKey,
        model,
        temperature: Number(temperature),
        agent: {
          provider: agentProvider,
          binaryPath: agentBinaryPath.trim(),
          model: agentModel.trim(),
          customCommand: agentCustomCmd.trim(),
          extraArgs: agentExtraArgs.trim(),
        },
      });
      onSaved?.();
      onClose();
    } finally {
      setSaving(false);
    }
  }

  async function handleTest() {
    setTesting(true);
    setTestResult(null);
    try {
      const res = await api.testConfig({ baseUrl, apiKey, model });
      setTestResult({ ok: true, msg: `连接成功（返回：${res.reply}）` });
    } catch (err) {
      setTestResult({ ok: false, msg: err.message });
    } finally {
      setTesting(false);
    }
  }

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="settings-title"
      className="fixed inset-0 z-50 bg-black/65 flex items-center justify-center p-4 overflow-y-auto"
    >
      <div className="bg-[#12171f] text-[#edf1f7] rounded-[10px] shadow-[0_24px_64px_rgba(0,0,0,0.6)] border border-[#283445] w-full max-w-xl overflow-hidden my-auto">
        <div className="px-6 py-4 border-b border-[#202a37] flex items-center justify-between">
          <div>
            <h2 id="settings-title" className="text-[16px] font-semibold text-white">
              执行后端配置（本地 Coding Agent / LLM API）
            </h2>
            <p className="text-[12px] text-[#8b97a8] mt-0.5">
              像 T3 Code 一样直接透传任务给本地 Claude Code / Codex / OpenCode / 自定义 CLI，或直连 API
            </p>
          </div>
          <button
            type="button"
            aria-label="关闭设置"
            onClick={onClose}
            className="h-8 w-8 flex items-center justify-center rounded-[6px] text-[#8b97a8] hover:text-white hover:bg-[#1e2734] cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* 2-Tab Mode Switcher */}
        <div className="px-6 pt-3 border-b border-[#202a37] flex items-center gap-4 bg-[#0e131a]">
          <button
            type="button"
            onClick={() => setTab('agent')}
            className={`pb-2.5 text-[13px] font-medium border-b-2 -mb-px flex items-center gap-1.5 cursor-pointer ${
              tab === 'agent'
                ? 'border-[#34d399] text-white font-semibold'
                : 'border-transparent text-[#8b97a8] hover:text-[#edf1f7]'
            }`}
          >
            <Bot className="w-3.5 h-3.5 text-[#34d399]" />
            <span>本地 Coding Agent（透传 CLI）</span>
          </button>
          <button
            type="button"
            onClick={() => setTab('api')}
            className={`pb-2.5 text-[13px] font-medium border-b-2 -mb-px flex items-center gap-1.5 cursor-pointer ${
              tab === 'api'
                ? 'border-[#38bdf8] text-white font-semibold'
                : 'border-transparent text-[#8b97a8] hover:text-[#edf1f7]'
            }`}
          >
            <Sparkles className="w-3.5 h-3.5 text-[#38bdf8]" />
            <span>LLM API 直连</span>
          </button>
        </div>

        <form onSubmit={handleSave} className="p-6 space-y-4">
          {tab === 'agent' ? (
            <>
              <div className="flex items-center justify-between gap-2">
                <span className="text-[12.5px] font-medium text-[#cfd8e3]">
                  选择透传的本地 Agent CLI
                </span>
                <button
                  type="button"
                  onClick={handleRefreshAgents}
                  disabled={refreshingAgents}
                  className="h-7 px-2.5 rounded-[5px] border border-[#2a3647] bg-[#151c26] hover:bg-[#1f2937] text-[12px] text-[#cfd8e3] flex items-center gap-1.5 cursor-pointer"
                >
                  <RefreshCw className={`w-3 h-3 ${refreshingAgents ? 'animate-spin' : ''}`} />
                  <span>重新检测本机 CLI</span>
                </button>
              </div>

              <div className="space-y-1.5 max-h-[220px] overflow-y-auto scope-scroll pr-0.5">
                {/* Auto option */}
                <label
                  className={`flex items-start gap-2.5 p-2.5 rounded-[6px] border cursor-pointer transition-colors ${
                    agentProvider === 'auto'
                      ? 'bg-[#122620] border-[#34d399]/70'
                      : 'bg-[#0c1016] border-[#222c38] hover:border-[#334155]'
                  }`}
                >
                  <input
                    type="radio"
                    name="agentProvider"
                    checked={agentProvider === 'auto'}
                    onChange={() => setAgentProvider('auto')}
                    className="mt-0.5 accent-[#34d399]"
                  />
                  <div className="min-w-0 flex-1">
                    <div className="text-[13px] font-semibold text-[#f3f6fa]">
                      自动选择本机已就绪的 Agent CLI（推荐）
                    </div>
                    <div className="text-[11.5px] text-[#93a0b2]">
                      按 Claude Code → Codex → OpenCode → Antigravity 顺序自动使用第一个可用 CLI
                    </div>
                  </div>
                </label>

                {detectedAgents.map((ag) => (
                  <label
                    key={ag.id}
                    className={`flex items-start gap-2.5 p-2.5 rounded-[6px] border cursor-pointer transition-colors ${
                      agentProvider === ag.id
                        ? 'bg-[#122620] border-[#34d399]/70'
                        : 'bg-[#0c1016] border-[#222c38] hover:border-[#334155]'
                    }`}
                  >
                    <input
                      type="radio"
                      name="agentProvider"
                      checked={agentProvider === ag.id}
                      onChange={() => setAgentProvider(ag.id)}
                      className="mt-0.5 accent-[#34d399]"
                    />
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-[13px] font-semibold text-[#f3f6fa]">{ag.name}</span>
                        {ag.available ? (
                          <span className="px-1.5 py-0.5 rounded-[3px] bg-[#0f2e22] text-[#6ee7b7] font-mono text-[11px]">
                            就绪 · {ag.version}
                          </span>
                        ) : (
                          <span className="px-1.5 py-0.5 rounded-[3px] bg-[#2b200d] text-[#fde68a] font-mono text-[11px]">
                            未就绪
                          </span>
                        )}
                      </div>
                      {!ag.available && (
                        <div className="text-[11.5px] text-[#fca5a5] mt-0.5 break-all">
                          {ag.error}
                        </div>
                      )}
                      {!ag.available && ag.installHint && (
                        <div className="text-[11px] text-[#8b97a8] font-mono mt-0.5">
                          提示：{ag.installHint}
                        </div>
                      )}
                    </div>
                  </label>
                ))}

                {/* Custom CLI template */}
                <label
                  className={`flex items-start gap-2.5 p-2.5 rounded-[6px] border cursor-pointer transition-colors ${
                    agentProvider === 'custom'
                      ? 'bg-[#122620] border-[#34d399]/70'
                      : 'bg-[#0c1016] border-[#222c38] hover:border-[#334155]'
                  }`}
                >
                  <input
                    type="radio"
                    name="agentProvider"
                    checked={agentProvider === 'custom'}
                    onChange={() => setAgentProvider('custom')}
                    className="mt-0.5 accent-[#34d399]"
                  />
                  <div className="min-w-0 flex-1">
                    <div className="text-[13px] font-semibold text-[#f3f6fa] flex items-center gap-1.5">
                      <Terminal className="w-3.5 h-3.5 text-[#38bdf8]" />
                      <span>自定义本地 CLI 命令模板</span>
                    </div>
                    <div className="text-[11.5px] text-[#93a0b2]">
                      适合指定任意路径的 Claude / Codex / Antigravity / WSL 命令（支持 {'{promptFile}'} 与 {'{cwd}'}）
                    </div>
                  </div>
                </label>

                {/* Manual fallback */}
                <label
                  className={`flex items-start gap-2.5 p-2.5 rounded-[6px] border cursor-pointer transition-colors ${
                    agentProvider === 'manual'
                      ? 'bg-[#1a222e] border-[#38bdf8]/60'
                      : 'bg-[#0c1016] border-[#222c38] hover:border-[#334155]'
                  }`}
                >
                  <input
                    type="radio"
                    name="agentProvider"
                    checked={agentProvider === 'manual'}
                    onChange={() => setAgentProvider('manual')}
                    className="mt-0.5 accent-[#38bdf8]"
                  />
                  <div className="min-w-0 flex-1">
                    <div className="text-[13px] font-medium text-[#cfd8e3]">
                      仅生成任务文件（手动协作）
                    </div>
                    <div className="text-[11.5px] text-[#8b97a8]">
                      不自动启动本地进程，仅写入 PENDING_AGENT_TASK.md 等待手工转发
                    </div>
                  </div>
                </label>
              </div>

              {agentProvider === 'custom' ? (
                <div>
                  <label htmlFor="ag-custom" className="block text-[12.5px] font-medium text-[#cfd8e3] mb-1">
                    自定义命令模板
                  </label>
                  <input
                    id="ag-custom"
                    type="text"
                    value={agentCustomCmd}
                    onChange={(e) => setAgentCustomCmd(e.target.value)}
                    placeholder='例如：wsl claude -p "$(cat {promptFile})" --output-format stream-json'
                    className="w-full h-9 px-3 rounded-[5px] border border-[#2a3647] bg-[#0b0e12] font-mono text-[12px] text-white"
                  />
                </div>
              ) : (
                agentProvider !== 'manual' && (
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    <div>
                      <label htmlFor="ag-bin" className="block text-[12px] font-medium text-[#cfd8e3] mb-1">
                        可执行文件路径（可选覆盖）
                      </label>
                      <input
                        id="ag-bin"
                        type="text"
                        value={agentBinaryPath}
                        onChange={(e) => setAgentBinaryPath(e.target.value)}
                        placeholder="留空则使用默认 PATH 命令"
                        className="w-full h-8 px-2.5 rounded-[5px] border border-[#2a3647] bg-[#0b0e12] font-mono text-[12px] text-white"
                      />
                    </div>
                    <div>
                      <label htmlFor="ag-model" className="block text-[12px] font-medium text-[#cfd8e3] mb-1">
                        指定模型（可选）
                      </label>
                      <input
                        id="ag-model"
                        type="text"
                        value={agentModel}
                        onChange={(e) => setAgentModel(e.target.value)}
                        placeholder="例如：claude-sonnet-4-5 / o3"
                        className="w-full h-8 px-2.5 rounded-[5px] border border-[#2a3647] bg-[#0b0e12] font-mono text-[12px] text-white"
                      />
                    </div>
                  </div>
                )
              )}

              <div className="flex items-center justify-end gap-2 pt-3 border-t border-[#202a37]">
                <button
                  type="button"
                  onClick={onClose}
                  className="h-9 px-3.5 rounded-[5px] border border-[#2a3647] bg-[#151c26] text-[13px] font-medium text-[#cfd8e3] hover:bg-[#1f2937] cursor-pointer"
                >
                  取消
                </button>
                <button
                  type="submit"
                  disabled={saving}
                  className="h-9 px-4 rounded-[5px] bg-[#34d399] hover:bg-[#4ade80] text-[#052e1c] text-[13px] font-semibold cursor-pointer disabled:opacity-50"
                >
                  {saving ? '保存中…' : '保存 Agent 配置'}
                </button>
              </div>
            </>
          ) : (
            <>
              <div className="flex items-center gap-1.5 flex-wrap">
                <span className="text-[12px] text-[#8b97a8]">快速预设：</span>
                {API_PRESETS.map((p) => (
                  <button
                    key={p.label}
                    type="button"
                    onClick={() => {
                      setBaseUrl(p.baseUrl);
                      setModel(p.model);
                    }}
                    className="h-7 text-[12px] px-2.5 rounded-[5px] bg-[#1a222e] hover:bg-[#232f3f] text-[#e2e8f0] border border-[#2a3647] cursor-pointer"
                  >
                    {p.label}
                  </button>
                ))}
              </div>

              <div>
                <label htmlFor="cfg-url" className="block text-[12.5px] font-medium text-[#cfd8e3] mb-1.5">
                  API Base URL
                </label>
                <input
                  id="cfg-url"
                  type="text"
                  value={baseUrl}
                  onChange={(e) => setBaseUrl(e.target.value)}
                  className="w-full h-9 px-3 rounded-[5px] border border-[#2a3647] bg-[#0b0e12] font-mono text-[12.5px] text-white"
                />
              </div>

              <div>
                <label htmlFor="cfg-key" className="block text-[12.5px] font-medium text-[#cfd8e3] mb-1.5">
                  API Key
                </label>
                <input
                  id="cfg-key"
                  type="password"
                  value={apiKey}
                  onChange={(e) => setApiKey(e.target.value)}
                  placeholder="sk-...（本地 Ollama 可留空）"
                  className="w-full h-9 px-3 rounded-[5px] border border-[#2a3647] bg-[#0b0e12] font-mono text-[12.5px] text-white"
                />
              </div>

              <div className="grid grid-cols-3 gap-3">
                <div className="col-span-2">
                  <label htmlFor="cfg-model" className="block text-[12.5px] font-medium text-[#cfd8e3] mb-1.5">
                    Model Name
                  </label>
                  <input
                    id="cfg-model"
                    type="text"
                    value={model}
                    onChange={(e) => setModel(e.target.value)}
                    className="w-full h-9 px-3 rounded-[5px] border border-[#2a3647] bg-[#0b0e12] font-mono text-[12.5px] text-white"
                  />
                </div>
                <div>
                  <label htmlFor="cfg-temp" className="block text-[12.5px] font-medium text-[#cfd8e3] mb-1.5">
                    Temperature
                  </label>
                  <input
                    id="cfg-temp"
                    type="number"
                    step="0.1"
                    min="0"
                    max="1.5"
                    value={temperature}
                    onChange={(e) => setTemperature(e.target.value)}
                    className="w-full h-9 px-3 rounded-[5px] border border-[#2a3647] bg-[#0b0e12] font-mono text-[12.5px] text-white num"
                  />
                </div>
              </div>

              {testResult && (
                <div
                  className={`px-3 py-2 rounded-[5px] text-[12px] flex items-center gap-2 ${
                    testResult.ok
                      ? 'bg-[#0f2e22] text-[#6ee7b7]'
                      : 'bg-[#361520] text-[#fda4af]'
                  }`}
                >
                  {testResult.ok ? (
                    <CheckCircle2 className="w-4 h-4 shrink-0" />
                  ) : (
                    <XCircle className="w-4 h-4 shrink-0" />
                  )}
                  <span className="break-all">{testResult.msg}</span>
                </div>
              )}

              <div className="flex items-center justify-between pt-3 border-t border-[#202a37]">
                <button
                  type="button"
                  onClick={handleTest}
                  disabled={testing}
                  className="h-9 px-3 rounded-[5px] border border-[#2a3647] bg-[#151c26] hover:bg-[#1f2937] text-[13px] font-medium text-[#edf1f7] flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
                >
                  {testing && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                  <span>测试连接</span>
                </button>
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={onClose}
                    className="h-9 px-3.5 rounded-[5px] border border-[#2a3647] bg-[#151c26] text-[13px] font-medium text-[#cfd8e3] hover:bg-[#1f2937] cursor-pointer"
                  >
                    取消
                  </button>
                  <button
                    type="submit"
                    disabled={saving}
                    className="h-9 px-4 rounded-[5px] bg-[#faf8f3] hover:bg-white text-[#141413] text-[13px] font-semibold cursor-pointer disabled:opacity-50"
                  >
                    {saving ? '保存中…' : '保存配置'}
                  </button>
                </div>
              </div>
            </>
          )}
        </form>
      </div>
    </div>
  );
}
