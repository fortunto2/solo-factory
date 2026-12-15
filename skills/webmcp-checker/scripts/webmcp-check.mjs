// Local CLI and the container use the same read-only probe. Node 22+, Lightpanda on PATH.
import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';
import { randomInt } from 'node:crypto';

// Runs inside the inspected page. Collect only names and boolean metadata, never field values.
async function snapshot() {
  const api = document.modelContext ?? navigator.modelContext;
  const tools = await api?.getTools?.();
  const forms = Array.from(document.forms);
  return {
    url: location.href, ready: document.readyState === 'complete',
    tools: Array.isArray(tools) ? tools.slice(0, 50).map(t => ({
      name: String(t.name).slice(0, 100), description: !!t.description?.trim(),
      schema: !!t.inputSchema && typeof t.inputSchema === 'object',
    })) : null,
    formCount: forms.length,
    forms: forms.filter(f => f.hasAttribute('toolname') || f.hasAttribute('tooldescription')).slice(0, 50)
      .map(f => ({ name: (f.getAttribute('toolname') || '').trim().slice(0, 100),
        description: !!f.getAttribute('tooldescription')?.trim() })),
  };
}

async function inspect(url, port, signal) {
  let ws;
  for (let attempt = 0; attempt < 40; attempt++) {
    await sleep(75, undefined, { signal });
    ws = new WebSocket('ws://127.0.0.1:' + port + '/');
    if (await new Promise(resolve => {
      ws.onopen = () => resolve(true);
      ws.onerror = () => resolve(false);
    })) break;
  }
  if (ws.readyState !== WebSocket.OPEN) throw Error('Browser unavailable');
  let id = 0, sessionId;
  const pending = new Map();
  ws.onmessage = ({ data }) => {
    const msg = JSON.parse(data);
    pending.get(msg.id)?.(msg);
    pending.delete(msg.id);
  };
  function call(method, params = {}) {
    return new Promise((resolve, reject) => {
      pending.set(++id, m => m.error ? reject(Error(method)) : resolve(m.result));
      ws.send(JSON.stringify({ id, method, params, sessionId }));
    });
  }
  try {
    const { targetId } = await call('Target.createTarget', { url: 'about:blank' });
    sessionId = (await call('Target.attachToTarget', { targetId, flatten: true })).sessionId;
    await call('Page.enable');
    const navigation = await call('Page.navigate', { url });
    if (navigation.errorText) throw Error('Navigation failed');
    let previous;
    for (let i = 0; i < 8; i++) {
      await sleep(750, undefined, { signal });
      const { result } = await call('Runtime.evaluate', {
        expression: '(' + snapshot.toString() + ')()', returnByValue: true, awaitPromise: true,
      });
      const state = result?.value;
      if (!state?.ready || !state.url.startsWith('https://')) continue;
      if (previous && JSON.stringify(previous) === JSON.stringify(state) && (state.tools?.length || i >= 5)) return state;
      previous = state;
    }
    if (previous) return previous;
    throw Error('Page incomplete');
  } finally {
    ws.close();
  }
}

export async function scan(input) {
  const url = new URL(input);
  if (url.protocol !== 'https:' || url.username || url.password || url.port ||
      !/^[a-z0-9.-]+\.[a-z]{2,63}$/.test(url.hostname)) throw Error('Public HTTPS URL required');
  const port = randomInt(20000, 60000);
  const controller = new AbortController();
  const child = spawn('lightpanda', ['serve', '--host', '127.0.0.1', '--port', String(port),
    '--block-private-networks', '--block-urls', 'file:*', '--block-urls', 'http:*',
    '--disable-metrics', '--watchdog-ms', '3000', '--http-max-response-size', '4000000',
    '--http-timeout', '10000', '--http-max-concurrent', '8'],
    { stdio: 'ignore', env: { ...process.env, LIGHTPANDA_DISABLE_TELEMETRY: 'true' } });
  const ended = new Promise((_, reject) => {
    child.once('error', reject);
    child.once('exit', () => reject(Error('Browser stopped')));
  });
  const timer = setTimeout(() => child.kill('SIGKILL'), 18000);
  try {
    return await Promise.race([inspect(url.href, port, controller.signal), ended]);
  } finally {
    clearTimeout(timer);
    controller.abort();
    child.kill('SIGKILL');
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try { console.log(JSON.stringify(await scan(process.argv[2]), null, 2)); }
  catch (error) { console.error(error.message); process.exitCode = 1; }
}
