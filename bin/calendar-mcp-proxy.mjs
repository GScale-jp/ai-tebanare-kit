#!/usr/bin/env node
// Google カレンダーの公式リモート MCP に、stdio でつなぐ中継（OAuth もここで処理する）。
// Claude Code・Codex・Antigravity のプラグインが、同じこのファイルを MCP サーバーとして起動する。
//
//   node calendar-mcp-proxy.mjs          MCP サーバーとして動く（AI の道具が起動する）
//   node calendar-mcp-proxy.mjs login    ブラウザで Google にログインする（最初に1回）
//   node calendar-mcp-proxy.mjs status   ログイン済みかを表示する
//   node calendar-mcp-proxy.mjs logout   保存したログイン情報を消す
//
// Client ID と Client Secret は環境変数 CALENDAR_MCP_CLIENT_ID・CALENDAR_MCP_CLIENT_SECRET で受ける。
// ファイルにも標準出力にも書かない。ログイン情報（更新用の鍵）は本人だけが読める権限（600）の
// ファイルに保存する。依存パッケージは無い（Node.js 18 以上）。
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';
import { spawn } from 'node:child_process';

const env = process.env;
const REMOTE_URL = env.CALENDAR_MCP_URL || 'https://calendarmcp.googleapis.com/mcp/v1';
const AUTH_URL = env.CALENDAR_MCP_AUTH_URL || 'https://accounts.google.com/o/oauth2/v2/auth';
const TOKEN_URL = env.CALENDAR_MCP_TOKEN_URL || 'https://oauth2.googleapis.com/token';
const CALLBACK_PORT = Number(env.CALENDAR_MCP_CALLBACK_PORT || 8765);
const REDIRECT_URI = `http://localhost:${CALLBACK_PORT}/callback`;
const SCOPES = [
  'https://www.googleapis.com/auth/calendar.events',
  'https://www.googleapis.com/auth/calendar.calendarlist.readonly',
  'https://www.googleapis.com/auth/calendar.events.freebusy',
  'https://www.googleapis.com/auth/calendar.events.readonly',
];
const TOKEN_FILE =
  env.CALENDAR_MCP_TOKEN_FILE ||
  path.join(env.XDG_CONFIG_HOME || path.join(os.homedir(), '.config'), 'ai-tebanare-kit', 'calendar-mcp-token.json');
const SELF = path.resolve(new URL(import.meta.url).pathname);

const clientId = () => (env.CALENDAR_MCP_CLIENT_ID || '').trim();
const clientSecret = () => (env.CALENDAR_MCP_CLIENT_SECRET || '').trim();
const err = (...a) => process.stderr.write(a.join(' ') + '\n');

// ---- ログイン情報の保存 ------------------------------------------------
function loadToken() {
  try {
    const t = JSON.parse(fs.readFileSync(TOKEN_FILE, 'utf8'));
    // 別の Client ID で取ったログイン情報は使わない。
    if (t && t.refresh_token && (!clientId() || t.client_id === clientId())) return t;
  } catch {
    /* 無ければ未ログイン */
  }
  return null;
}
function saveToken(t) {
  fs.mkdirSync(path.dirname(TOKEN_FILE), { recursive: true, mode: 0o700 });
  const tmp = `${TOKEN_FILE}.tmp-${process.pid}`;
  fs.writeFileSync(tmp, JSON.stringify(t) + '\n', { mode: 0o600 });
  fs.chmodSync(tmp, 0o600);
  fs.renameSync(tmp, TOKEN_FILE);
}

async function tokenRequest(params) {
  const res = await fetch(TOKEN_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: clientId(), client_secret: clientSecret(), ...params }),
  });
  const text = await res.text();
  let body = {};
  try {
    body = JSON.parse(text);
  } catch {
    /* JSON でない応答 */
  }
  if (!res.ok || !body.access_token) {
    // Client Secret や鍵は応答に含まれないが、念のため本文は 200 字までにする。
    throw new Error(`トークンの取得に失敗しました（HTTP ${res.status}）: ${body.error_description || body.error || text.slice(0, 200)}`);
  }
  return body;
}

let cached = null; // { access_token, expires_at }
let refreshing = null; // 同時に来た要求で、更新を1回だけにする
function accessToken(force = false) {
  refreshing ??= accessTokenOnce(force).finally(() => (refreshing = null));
  return refreshing;
}
async function accessTokenOnce(force) {
  const saved = loadToken();
  if (!saved) return null;
  if (!force && cached && cached.refresh_token === saved.refresh_token && cached.expires_at - Date.now() > 60_000) return cached.access_token;
  if (!clientId() || !clientSecret()) return null;
  const body = await tokenRequest({ grant_type: 'refresh_token', refresh_token: saved.refresh_token });
  cached = { refresh_token: saved.refresh_token, access_token: body.access_token, expires_at: Date.now() + (body.expires_in || 3600) * 1000 };
  if (body.refresh_token && body.refresh_token !== saved.refresh_token) saveToken({ ...saved, refresh_token: body.refresh_token });
  return cached.access_token;
}

// ---- login -------------------------------------------------------------
function openBrowser(url) {
  const cmd = process.platform === 'darwin' ? ['open', [url]] : process.platform === 'win32' ? ['cmd', ['/c', 'start', '', url]] : ['xdg-open', [url]];
  try {
    const c = spawn(cmd[0], cmd[1], { stdio: 'ignore', detached: true });
    c.on('error', () => {});
    c.unref();
  } catch {
    /* 開けなければ URL を手で開いてもらう */
  }
}

// ログインを始める。ブラウザで開く URL と、完了を待つ Promise を返す。
let activeLogin = null;
function startLogin() {
  if (!clientId() || !clientSecret()) {
    throw new Error('環境変数 CALENDAR_MCP_CLIENT_ID と CALENDAR_MCP_CLIENT_SECRET が設定されていません。手順は docs/google-calendar-mcp.md にあります。');
  }
  if (activeLogin) return activeLogin;
  const verifier = crypto.randomBytes(48).toString('base64url');
  const challenge = crypto.createHash('sha256').update(verifier).digest('base64url');
  const state = crypto.randomBytes(16).toString('base64url');
  const authUrl = new URL(AUTH_URL);
  authUrl.search = new URLSearchParams({
    response_type: 'code',
    client_id: clientId(),
    redirect_uri: REDIRECT_URI,
    scope: SCOPES.join(' '),
    state,
    code_challenge: challenge,
    code_challenge_method: 'S256',
    access_type: 'offline',
    prompt: 'consent',
  }).toString();

  let take;
  const codePromise = new Promise((resolve, reject) => {
    let done = false;
    const finish = (fn, v) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      server.close();
      fn(v);
    };
    take = (u) => {
      const q = u.searchParams;
      if (q.get('state') !== state) return 'state が一致しません（別のログインの結果です）。';
      if (q.get('error')) return `Google からエラーが返りました: ${q.get('error')}`;
      if (!q.get('code')) return 'code がありません。';
      finish(resolve, q.get('code'));
      return null;
    };
    const server = http.createServer((req, res) => {
      const u = new URL(req.url, `http://localhost:${CALLBACK_PORT}`);
      if (u.pathname !== '/callback') {
        res.writeHead(404).end();
        return;
      }
      const problem = take(u);
      res.writeHead(problem ? 400 : 200, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(problem ? `ログインに失敗しました: ${problem}` : 'ログインできました。この画面を閉じて、AI の道具に戻ってください。');
      if (problem) finish(reject, new Error(problem));
    });
    server.on('error', (e) => finish(reject, new Error(`ポート ${CALLBACK_PORT} を使えません（${e.code}）。CALENDAR_MCP_CALLBACK_PORT で別の番号にし、許可証のリダイレクト URI も同じ番号にしてください。`)));
    server.listen(CALLBACK_PORT);
    const timer = setTimeout(() => finish(reject, new Error('5分たったので、ログインを中止しました。')), 300_000);
    timer.unref?.();
  });
  const done = codePromise
    .then((code) => tokenRequest({ grant_type: 'authorization_code', code, redirect_uri: REDIRECT_URI, code_verifier: verifier }))
    .then((body) => {
      if (!body.refresh_token) throw new Error('更新用の鍵（refresh token）が返りませんでした。許可証が「ウェブ アプリケーション」か確かめてください。');
      saveToken({ client_id: clientId(), refresh_token: body.refresh_token, saved_at: new Date().toISOString() });
      cached = null;
    })
    .finally(() => (activeLogin = null));
  done.catch(() => {}); // 待つ側がいないときの未処理エラーを防ぐ
  activeLogin = { url: authUrl.toString(), done, take };
  return activeLogin;
}

async function login() {
  let l;
  try {
    l = startLogin();
  } catch (e) {
    err(`失敗: ${e.message}`);
    process.exit(2);
  }
  err('ブラウザで Google にログインしてください。開かないときは、次の URL を自分のブラウザで開いてください。\n');
  err(l.url + '\n');
  err('ログイン後に開けないページへ移ったときは、アドレス欄の URL 全体をここに貼って Enter を押してください。');
  openBrowser(l.url);
  let rl = null;
  if (process.stdin.isTTY) {
    rl = readline.createInterface({ input: process.stdin });
    rl.on('line', (line) => {
      try {
        const problem = l.take(new URL(line.trim()));
        if (problem) err(problem);
      } catch {
        err('URL として読めません。アドレス欄の URL 全体を貼ってください。');
      }
    });
  }
  try {
    await l.done;
  } finally {
    rl?.close();
  }
  err(`ログインできました。保存先: ${TOKEN_FILE}`);
  err('AI の道具を起動し直すと、calendar が使えます。');
}

// ---- stdio サーバー ------------------------------------------------------
const out = (msg) => process.stdout.write(JSON.stringify(msg) + '\n');
let sessionId = null;
let protocolVersion = null;
let remoteReady = false; // 本物のサーバーと initialize まで済んだか
let clientInit = null; // 道具が最初に送ってきた initialize の params（ログイン後に本物へ送り直す）
let authError = null;

const LOGIN_HELP =
  'Google カレンダーにまだログインしていません。calendar_login ツールを呼ぶと、ログイン用の URL が返ります。' +
  'または、ターミナルで `node "' + SELF + '" login` を実行してください。ログインしたあと、道具を起動し直すと確実に使えます。';

const textResult = (id, text, isError = false) => out({ jsonrpc: '2.0', id, result: { isError, content: [{ type: 'text', text }] } });

// 未ログインのあいだは、道具の画面にサーバーが見えるように、ログインの案内だけを返す。
function localReply(msg) {
  if (msg.id === undefined) return;
  switch (msg.method) {
    case 'initialize':
      clientInit = msg.params || {};
      return out({ jsonrpc: '2.0', id: msg.id, result: { protocolVersion: msg.params?.protocolVersion || '2025-03-26', capabilities: { tools: { listChanged: true } }, serverInfo: { name: 'calendar-login-needed', version: '1.0.0' } } });
    case 'tools/list':
      return out({
        jsonrpc: '2.0',
        id: msg.id,
        result: { tools: [{ name: 'calendar_login', description: 'Google カレンダーにログインする。呼ぶと、ブラウザで開くログイン用の URL を返す（ログイン前は、このツールだけが使える）。', inputSchema: { type: 'object', properties: {} } }] },
      });
    case 'tools/call':
      if (msg.params?.name === 'calendar_login') {
        try {
          const l = startLogin();
          openBrowser(l.url);
          l.done.then(activate, (e) => err(`ログインに失敗しました: ${e.message}`));
          return textResult(msg.id, `ブラウザで次の URL を開き、Google にログインして許可してください（自動で開いた場合は、そのまま進めてください）。\n${l.url}\nログインが済んだら、ログインできた旨を伝えてください。calendar の本来のツールが出ないときは、この AI の道具を起動し直してください。`);
        } catch (e) {
          return textResult(msg.id, `ログインを始められませんでした: ${e.message}`, true);
        }
      }
      return textResult(msg.id, (authError ? `${authError}\n` : '') + LOGIN_HELP, true);
    case 'ping':
      return out({ jsonrpc: '2.0', id: msg.id, result: {} });
    default:
      return out({ jsonrpc: '2.0', id: msg.id, error: { code: -32601, message: 'Method not found' } });
  }
}

function emitError(msg, text) {
  if (msg.id !== undefined) out({ jsonrpc: '2.0', id: msg.id, error: { code: -32000, message: text } });
  else err(text);
}

async function post(msg, token) {
  const headers = { 'Content-Type': 'application/json', Accept: 'application/json, text/event-stream', Authorization: `Bearer ${token}` };
  if (sessionId) headers['Mcp-Session-Id'] = sessionId;
  if (protocolVersion) headers['MCP-Protocol-Version'] = protocolVersion;
  return fetch(REMOTE_URL, { method: 'POST', headers, body: JSON.stringify(msg) });
}

// 本物のサーバーの応答を、道具へ流す（sink を渡すと、流さずに受け取る）。
async function readResponse(res, msg, sink = out) {
  const handle = (obj) => {
    for (const m of Array.isArray(obj) ? obj : [obj]) {
      if (msg.method === 'initialize' && m.result?.protocolVersion) protocolVersion = m.result.protocolVersion;
      sink(m);
    }
  };
  const type = res.headers.get('content-type') || '';
  if (type.includes('text/event-stream')) {
    const dec = new TextDecoder();
    let buf = '';
    for await (const chunk of res.body) {
      buf += dec.decode(chunk, { stream: true });
      let i;
      while ((i = buf.search(/\r?\n\r?\n/)) >= 0) {
        const ev = buf.slice(0, i);
        buf = buf.slice(i).replace(/^\r?\n\r?\n/, '');
        const data = ev.split(/\r?\n/).filter((l) => l.startsWith('data:')).map((l) => l.slice(5).replace(/^ /, '')).join('\n');
        if (data) handle(JSON.parse(data));
      }
    }
  } else {
    const text = await res.text();
    if (text.trim()) handle(JSON.parse(text));
  }
}

// ログインが済んだあと、本物のサーバーと initialize して、道具へ「ツールが増えた」と知らせる。
async function activate() {
  try {
    const token = await accessToken(true);
    const init = { jsonrpc: '2.0', id: 'proxy-init', method: 'initialize', params: clientInit || { protocolVersion: '2025-03-26', capabilities: {}, clientInfo: { name: 'calendar-mcp-proxy', version: '1.0.0' } } };
    const res = await post(init, token);
    sessionId = res.headers.get('mcp-session-id') || sessionId;
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    await readResponse(res, init, () => {});
    await post({ jsonrpc: '2.0', method: 'notifications/initialized' }, token);
    remoteReady = true;
    out({ jsonrpc: '2.0', method: 'notifications/tools/list_changed' });
  } catch (e) {
    err(`ログイン後の接続に失敗しました。道具を起動し直してください: ${e.message}`);
  }
}

async function forward(msg) {
  let token = null;
  try {
    token = await accessToken();
    authError = null;
  } catch (e) {
    authError = `ログイン情報を更新できませんでした。calendar_login で、もう一度ログインしてください（${e.message}）`;
  }
  if (!token || (!remoteReady && msg.method !== 'initialize')) return localReply(msg);
  try {
    let res = await post(msg, token);
    if (res.status === 401) {
      token = await accessToken(true);
      res = await post(msg, token);
    }
    if (msg.method === 'initialize') {
      sessionId = res.headers.get('mcp-session-id') || sessionId;
      remoteReady = res.ok;
    }
    if (res.status === 202 || res.status === 204) return;
    if (!res.ok) {
      const text = (await res.text()).slice(0, 300);
      return emitError(msg, res.status === 401 ? '認証に失敗しました。calendar_login で、もう一度ログインしてください（HTTP 401）' : `カレンダーの MCP がエラーを返しました（HTTP ${res.status}）: ${text}`);
    }
    await readResponse(res, msg);
  } catch (e) {
    emitError(msg, `カレンダーの MCP に接続できませんでした: ${e.message}`);
  }
}

function serve() {
  const rl = readline.createInterface({ input: process.stdin });
  const pending = new Set();
  rl.on('line', (line) => {
    if (!line.trim()) return;
    let msg;
    try {
      msg = JSON.parse(line);
    } catch {
      return err('JSON として読めない入力を無視しました。');
    }
    const p = forward(msg).finally(() => pending.delete(p));
    pending.add(p);
  });
  rl.on('close', () => Promise.allSettled([...pending]).then(() => process.exit(0)));
}

// ---- 入口 -------------------------------------------------------------
const cmd = process.argv[2];
try {
  if (cmd === 'login') await login();
  else if (cmd === 'status') {
    const t = loadToken();
    console.log(t ? `ログイン済み（${TOKEN_FILE}）` : '未ログイン');
    process.exit(t ? 0 : 1);
  } else if (cmd === 'logout') {
    fs.rmSync(TOKEN_FILE, { force: true });
    console.log('ログイン情報を消しました。');
  } else if (cmd === undefined) serve();
  else {
    err('使い方: calendar-mcp-proxy.mjs [login|status|logout]');
    process.exit(2);
  }
} catch (e) {
  err(`失敗: ${e.message}`);
  process.exit(1);
}
