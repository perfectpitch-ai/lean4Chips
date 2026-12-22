const API_BASE = '/api';

async function req(url, options = {}) {
  const resp = await fetch(`${API_BASE}${url}`, {
    headers: { 'Content-Type': 'application/json', ...(options.headers || {}) },
    ...options,
  });
  const data = await resp.json().catch(() => ({}));
  if (!resp.ok) {
    throw new Error(data.error || `请求失败 (${resp.status})`);
  }
  return data;
}

export const api = {
  health: (refresh = false) => req(refresh ? '/health?refresh=1' : '/health'),
  getAgents: () => req('/agents'),
  getConfig: () => req('/config'),
  saveConfig: (cfg) => req('/config', { method: 'PUT', body: JSON.stringify(cfg) }),
  testConfig: (cfg) => req('/config/test', { method: 'POST', body: JSON.stringify(cfg) }),

  listSessions: () => req('/sessions'),
  getSession: (id) => req(`/sessions/${id}`),
  createSession: (payload) => req('/sessions', { method: 'POST', body: JSON.stringify(payload) }),
  patchSession: (id, payload) =>
    req(`/sessions/${id}`, { method: 'PATCH', body: JSON.stringify(payload) }),
  deleteSession: (id) => req(`/sessions/${id}`, { method: 'DELETE' }),

  startRound: (id) => req(`/sessions/${id}/start`, { method: 'POST' }),
  cancelSession: (id) => req(`/sessions/${id}/cancel`, { method: 'POST' }),
  submitAnswers: (id, answers, autoNextRound = true) =>
    req(`/sessions/${id}/answer`, {
      method: 'POST',
      body: JSON.stringify({ answers, autoNextRound }),
    }),
  runProve: (id) => req(`/sessions/${id}/prove`, { method: 'POST' }),

  checkLean: (code, sessionId, filename, roundNumber) =>
    req('/lean/check', {
      method: 'POST',
      body: JSON.stringify({ code, sessionId, filename, roundNumber }),
    }),

  parseSpecFile: async (file) => {
    const base64 = await new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        const res = String(reader.result || '');
        const comma = res.indexOf(',');
        resolve(comma !== -1 ? res.slice(comma + 1) : res);
      };
      reader.onerror = () => reject(new Error('读取本地文件失败'));
      reader.readAsDataURL(file);
    });
    return req('/parse-spec-file', {
      method: 'POST',
      body: JSON.stringify({ filename: file.name, base64 }),
    });
  },
};

export function subscribeSession(id, onSession, onDeleted) {
  const es = new EventSource(`${API_BASE}/sessions/${id}/events`);
  es.addEventListener('session', (e) => {
    try {
      onSession(JSON.parse(e.data));
    } catch {
      // ignore
    }
  });
  es.addEventListener('deleted', () => {
    onDeleted?.();
  });
  return () => es.close();
}
