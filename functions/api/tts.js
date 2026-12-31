// Cloudflare Pages Function: /api/tts
// Optional server-side proxy to a user-configured remote GPT-SoVITS / EchoWebVoice HTTPS endpoint
// (e.g., via Cloudflare Tunnel or a GPU host) so public visitors never see the upstream token.

const MAX_BODY_BYTES = 4096;
const MAX_TEXT_CHARS = 360;
const LIMIT_PER_MINUTE = 18;
const LIMIT_PER_HOUR = 120;
const HEALTH_CACHE_TTL_SEC = 20;
const HEALTH_TIMEOUT_MS = 2500;
const ALLOWED_EMOTIONS = new Set([
  'smile', 'happy', 'joy', 'shy', 'sad', 'angry', 'surprised', 'focus', 'comfort', 'care', 'neutral',
  'daily', 'proud', 'smirk', 'disdain', 'speechless', 'tsundere', 'puff', 'hurt', 'sleepy', 'serious', 'gentle', 'jealous'
]);

function jsonResponse(payload, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      ...extraHeaders
    }
  });
}

function isAllowedOrigin(request) {
  const origin = request.headers.get('Origin');
  if (!origin) return true;
  try {
    const reqUrl = new URL(request.url);
    const origUrl = new URL(origin);
    if (origUrl.origin === reqUrl.origin) return true;
    if (origUrl.hostname === 'localhost' || origUrl.hostname === '127.0.0.1') return true;
    if (origUrl.hostname.endsWith('.project-echo-254.pages.dev')) return true;
    return false;
  } catch {
    return false;
  }
}

function resolveUpstreamUrl(rawUrl) {
  const value = String(rawUrl || '').trim();
  if (!value || /[\s\\?#]/.test(value)) return '';
  try {
    const u = new URL(value);
    if (u.protocol !== 'https:' || u.username || u.password) return '';
    let path = u.pathname.replace(/\/+$/, '');
    if (!path.endsWith('/tts') && !path.endsWith('/audio/speech')) {
      path += '/tts';
    }
    return u.origin + path;
  } catch {
    return '';
  }
}

function resolveHealthUrl(upstream) {
  try {
    return new URL(upstream).origin + '/health';
  } catch {
    return '';
  }
}

async function writeHealthCache(cache, healthUrl, payload, context) {
  if (!cache || !healthUrl) return;
  const cacheReq = new Request(`https://echo-tts-health.internal/v2/${encodeURIComponent(healthUrl)}`);
  const putPromise = cache.put(
    cacheReq,
    new Response(JSON.stringify(payload), {
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': `public, max-age=${HEALTH_CACHE_TTL_SEC}`
      }
    })
  );
  try {
    if (context && typeof context.waitUntil === 'function') {
      context.waitUntil(putPromise);
    } else {
      await putPromise;
    }
  } catch {
    // Ignore transient edge cache write errors.
  }
}

async function probeUpstreamHealth(upstream, context) {
  const healthUrl = resolveHealthUrl(upstream);
  if (!healthUrl) return { online: false, device: '' };
  const cache = typeof caches !== 'undefined' ? caches.default : null;
  const cacheReq = new Request(`https://echo-tts-health.internal/v2/${encodeURIComponent(healthUrl)}`);
  if (cache) {
    try {
      const hit = await cache.match(cacheReq);
      if (hit) {
        const parsed = await hit.json();
        if (parsed && typeof parsed.online === 'boolean') return parsed;
      }
    } catch {
      // Proceed to live probe on cache read error.
    }
  }
  let result = { online: false, device: '' };
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), HEALTH_TIMEOUT_MS);
  try {
    const resp = await fetch(healthUrl, {
      method: 'GET',
      redirect: 'manual',
      signal: controller.signal
    });
    if (resp.ok) {
      const info = await resp.json().catch(() => null);
      if (info && info.ok) {
        result = { online: true, device: typeof info.device === 'string' ? info.device : '' };
      }
    }
  } catch {
    result = { online: false, device: '' };
  } finally {
    clearTimeout(timer);
  }
  await writeHealthCache(cache, healthUrl, result, context);
  return result;
}

async function hashIp(rawIp) {
  const data = new TextEncoder().encode(`echo-tts-rl-v1:${rawIp}`);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(digest).slice(0, 12))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

async function checkBucket(cache, key, limit, ttlSec, context) {
  const cacheReq = new Request(`https://echo-tts-ratelimit.internal/${key}`);
  let count = 0;
  try {
    const hit = await cache.match(cacheReq);
    if (hit) {
      const parsed = Number.parseInt(await hit.text(), 10);
      if (Number.isFinite(parsed) && parsed > 0) count = parsed;
    }
  } catch {
    return { allowed: true, remaining: limit, resetSec: ttlSec };
  }
  if (count >= limit) {
    return { allowed: false, remaining: 0, resetSec: ttlSec };
  }
  const next = count + 1;
  const putPromise = cache.put(
    cacheReq,
    new Response(String(next), { headers: { 'Cache-Control': `public, max-age=${ttlSec}` } })
  );
  if (context && typeof context.waitUntil === 'function') {
    context.waitUntil(putPromise);
  } else {
    await putPromise;
  }
  return { allowed: true, remaining: Math.max(0, limit - next), resetSec: ttlSec };
}

async function enforceRateLimit(request, context) {
  const cache = typeof caches !== 'undefined' ? caches.default : null;
  if (!cache) return { allowed: true, remaining: LIMIT_PER_MINUTE, retryAfter: 0 };
  const rawIp =
    request.headers.get('CF-Connecting-IP') ||
    request.headers.get('X-Forwarded-For')?.split(',')[0]?.trim() ||
    'unknown';
  const ipHash = await hashIp(rawIp);
  const nowSec = Math.floor(Date.now() / 1000);
  const minRes = await checkBucket(cache, `tm/${ipHash}/${Math.floor(nowSec / 60)}`, LIMIT_PER_MINUTE, 65, context);
  if (!minRes.allowed) {
    return { allowed: false, remaining: 0, retryAfter: 60 - (nowSec % 60), reason: 'minute' };
  }
  const hourRes = await checkBucket(cache, `th/${ipHash}/${Math.floor(nowSec / 3600)}`, LIMIT_PER_HOUR, 3660, context);
  if (!hourRes.allowed) {
    return { allowed: false, remaining: 0, retryAfter: 3600 - (nowSec % 3600), reason: 'hour' };
  }
  return { allowed: true, remaining: Math.min(minRes.remaining, hourRes.remaining), retryAfter: 0 };
}

export async function onRequestGet(context) {
  const upstream = resolveUpstreamUrl(context.env?.ECHO_GSV_URL);
  const configured = Boolean(upstream);
  let probe = false;
  try {
    if (context.request?.url) {
      probe = new URL(context.request.url).searchParams.get('probe') === '1';
    }
  } catch {
    probe = false;
  }
  let available = configured;
  let online = configured;
  let device = '';
  if (configured && probe) {
    const health = await probeUpstreamHealth(upstream, context);
    available = health.online;
    online = health.online;
    device = health.device || '';
  }
  return jsonResponse({
    ok: true,
    configured,
    available,
    online,
    device,
    provider: 'echo-gsv-proxy',
    personas: ['claude', 'kurisu', 'gpt'],
    limits: { perMinute: LIMIT_PER_MINUTE, perHour: LIMIT_PER_HOUR, maxChars: MAX_TEXT_CHARS }
  });
}

export async function onRequestPost(context) {
  const { request, env } = context;
  if (!isAllowedOrigin(request)) {
    return jsonResponse({ error: '不允许跨站调用该接口。' }, 403);
  }
  const upstream = resolveUpstreamUrl(env?.ECHO_GSV_URL);
  if (!upstream) {
    return jsonResponse({ error: '公网实时 GSV 后端未配置。' }, 503);
  }
  const contentType = (request.headers.get('Content-Type') || '').toLowerCase();
  if (!contentType.includes('application/json')) {
    return jsonResponse({ error: '仅支持 application/json 请求体。' }, 415);
  }
  let raw = '';
  try {
    raw = await request.text();
  } catch {
    return jsonResponse({ error: '读取请求失败。' }, 400);
  }
  if (!raw || raw.length > MAX_BODY_BYTES) {
    return jsonResponse({ error: '请求内容无效或过长。' }, 400);
  }
  let body;
  try {
    body = JSON.parse(raw);
  } catch {
    return jsonResponse({ error: 'JSON 解析失败。' }, 400);
  }
  const text = typeof body?.text === 'string' ? body.text.replace(/\r\n?/g, '\n').trim().slice(0, MAX_TEXT_CHARS) : '';
  if (!text) {
    return jsonResponse({ error: '缺少朗读文本。' }, 400);
  }
  const persona = body?.persona === 'kurisu' ? 'kurisu' : (body?.persona === 'gpt' ? 'gpt' : 'claude');
  const rawEmo = typeof body?.emotion === 'string' ? body.emotion.trim().toLowerCase() : '';
  const emotion = ALLOWED_EMOTIONS.has(rawEmo) ? rawEmo : '';

  const rate = await enforceRateLimit(request, context);
  if (!rate.allowed) {
    return jsonResponse(
      { error: '语音合成频率稍快，请稍后再试。', code: 'RATE_LIMITED', retryAfter: rate.retryAfter },
      429,
      { 'Retry-After': String(Math.max(1, rate.retryAfter)) }
    );
  }

  const headers = { 'Content-Type': 'application/json' };
  const token = String(env?.ECHO_GSV_TOKEN || '').trim();
  if (token) headers.Authorization = `Bearer ${token}`;

  const cache = typeof caches !== 'undefined' ? caches.default : null;
  const healthUrl = resolveHealthUrl(upstream);

  let upstreamResp;
  try {
    upstreamResp = await fetch(upstream, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        text,
        persona,
        voice: persona,
        emotion,
        text_lang: 'all_ja',
        media_type: 'wav',
        streaming_mode: false
      }),
      redirect: 'manual'
    });
  } catch (err) {
    await writeHealthCache(cache, healthUrl, { online: false, device: '' }, context);
    console.log(JSON.stringify({ event: 'tts_upstream_error', error: String(err?.message || err).slice(0, 160) }));
    return jsonResponse({ error: '实时 GSV 后端当前离线或不可达。', code: 'GSV_OFFLINE' }, 502);
  }

  if (upstreamResp.status >= 300 && upstreamResp.status < 400) {
    await writeHealthCache(cache, healthUrl, { online: false, device: '' }, context);
    return jsonResponse({ error: '上游语音地址发生重定向，已拒绝转发。', code: 'GSV_REDIRECT' }, 502);
  }
  if (!upstreamResp.ok) {
    if (upstreamResp.status >= 500) {
      await writeHealthCache(cache, healthUrl, { online: false, device: '' }, context);
    }
    return jsonResponse({ error: `上游语音合成返回 HTTP ${upstreamResp.status}。`, code: 'GSV_ERROR' }, 502);
  }

  const reportedPersona = upstreamResp.headers.get('X-Echo-Persona');
  if (reportedPersona && reportedPersona !== persona) {
    return jsonResponse({ error: '语音服务返回了其他角色的音频。', code: 'GSV_PERSONA_MISMATCH' }, 502);
  }
  const audioBytes = await upstreamResp.arrayBuffer();
  const outHeaders = {
    'Content-Type': upstreamResp.headers.get('Content-Type') || 'audio/wav',
    'Cache-Control': 'no-store',
    'X-Echo-Persona': persona,
    'X-RateLimit-Remaining': String(rate.remaining)
  };
  const echoTempo = upstreamResp.headers.get('X-Echo-Tempo');
  if (echoTempo) outHeaders['X-Echo-Tempo'] = echoTempo;
  const echoEmotion = upstreamResp.headers.get('X-Echo-Emotion');
  if (echoEmotion) outHeaders['X-Echo-Emotion'] = echoEmotion;
  return new Response(audioBytes, { status: 200, headers: outHeaders });
}
