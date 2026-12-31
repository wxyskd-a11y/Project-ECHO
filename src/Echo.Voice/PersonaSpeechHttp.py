"""Lightweight local HTTP bridge for Project ECHO Japanese TTS (Claude 0.95x native, Kurisu and GPT 1.0x).

Exposes GPT-SoVITS v2 (`POST /tts`), OpenAI TTS (`POST /v1/audio/speech`), and `GET /health`
over localhost (127.0.0.1) with CORS + Private Network Access headers for https://project-echo-254.pages.dev,
optional Bearer token auth, emotion-adaptive voice synthesis, and per-IP rate limiting.
"""
import argparse
import hashlib
import hmac
import json
import os
import re
import sys
import threading
import time
from collections import defaultdict, deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

# Load sibling PersonaSpeech module (preserving stdout for HTTP logs by restoring fd 1 after import).
_THIS_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(_THIS_DIR))
_ORIG_STDOUT = os.dup(1)
import PersonaSpeech as ps  # noqa: E402
os.dup2(_ORIG_STDOUT, 1)
os.close(_ORIG_STDOUT)

_SYNTH_LOCK = threading.Lock()
_RATE_LOCK = threading.Lock()
_RATE_HITS = defaultdict(deque)

_ALLOWED_ORIGINS = {
    'https://project-echo-254.pages.dev',
    'http://127.0.0.1:8080',
    'http://localhost:8080',
}
_ORIGIN_RE = re.compile(
    r'^https?://(127\.0\.0\.1|localhost)(:\d+)?$'
    r'|^https://[a-z0-9-]+\.project-echo-254\.pages\.dev$'
)
_EMO_HEAD_RE = re.compile(r'^(?:\[EMO\s*:\s*([a-z]+)\]\s*)+', re.I)
_ZH_SPLIT_RE = re.compile(r'^(?P<main>.+?)\n+\s*(?:\[ZH\]|【中文】|中文[:：]).*$', re.S)
_ZH_TAIL_RE = re.compile(r'^(?P<main>.+?)\n+\s*\[Z(?:H\]?)?\s*$', re.S)
_ALLOWED_EMOTIONS = {
    'smile', 'happy', 'joy', 'shy', 'sad', 'angry', 'surprised', 'focus', 'comfort', 'care', 'neutral',
    'daily', 'proud', 'smirk', 'disdain', 'speechless', 'tsundere', 'puff', 'hurt', 'sleepy', 'serious', 'gentle', 'jealous',
}


def _installed_personas() -> list[str]:
    out = []
    for who in ('claude', 'kurisu', 'gpt'):
        d = ps.root / who
        ref = d / 'reference'
        if d.is_dir() and any(d.glob('*.ckpt')) and any(d.glob('*.pth')) and (ref / 'reference.wav').is_file():
            out.append(who)
    return out or ['claude', 'kurisu']


def _clean_text(raw: str) -> tuple[str, str]:
    if not isinstance(raw, str):
        return '', ''
    text = raw.replace('\r\n', '\n').replace('\r', '\n').strip()
    inline_emo = ''
    em = _EMO_HEAD_RE.match(text)
    if em:
        cand = (em.group(1) or '').lower()
        if cand in _ALLOWED_EMOTIONS:
            inline_emo = cand
        text = text[em.end():].strip()
    m = _ZH_SPLIT_RE.match(text) or _ZH_TAIL_RE.match(text)
    if m:
        text = m.group('main')
    text = re.sub(r'(?s)(~~~|```).*?(?:\1|$)', ' ', text)
    text = re.sub(r'!?\[([^\]]*)\]\((?:[^()]|\([^()]*\))*\)', r'\1', text)
    text = re.sub(r'https?://[^\s<>，。！？；、]+', ' ', text)
    text = re.sub(r'[`*]+|__', '', text)
    text = re.sub(r'\s+', ' ', text).strip()
    return text[:600], inline_emo


def _resolve_persona(payload: dict) -> str:
    for key in ('persona', 'voice', 'speaker'):
        val = str(payload.get(key) or '').strip().lower()
        if not val:
            continue
        if 'gpt' in val or '龙娘' in val or 'dragon' in val:
            return 'gpt'
        if 'kurisu' in val or '红莉栖' in val or '紅莉栖' in val:
            return 'kurisu'
        if 'claude' in val or 'hayami' in val or '早见' in val:
            return 'claude'
    return 'claude'


def _find_cached_wav(who: str, raw_text: str, clean_text: str) -> tuple[bytes | None, str]:
    lines_dir = ps.root / who / 'lines'
    seen = []
    for cand in (raw_text.strip(), clean_text.strip()):
        if cand and cand not in seen:
            seen.append(cand)
    if who == 'gpt' and not os.environ.get('ECHO_PERSONA_VOICE_DIR'):
        library = _THIS_DIR.parents[1] / 'runtime' / 'echo-voice' / 'builtin' / 'gpt'
        for cand in seen:
            normalized = re.sub(r'\s+', ' ', cand)
            key = hashlib.sha256(normalized.encode('utf-8')).hexdigest()
            wav = library / f'{key}.wav'
            if wav.is_file() and wav.stat().st_size > 44:
                return wav.read_bytes(), 'native'
    for cand in seen:
        h = hashlib.sha256(cand.encode('utf-8')).hexdigest()
        if who == 'claude':
            dp = lines_dir / f'desktop095-v1-{h}.wav'
            if dp.is_file() and dp.stat().st_size > 44:
                return dp.read_bytes(), 'native'
        p = lines_dir / f'v1-{h}.wav'
        if p.is_file() and p.stat().st_size > 44:
            return p.read_bytes(), ('native' if who != 'claude' else '')
    return None, ''


def _allow_origin(origin: str, extra_origins: set[str]) -> bool:
    if not origin:
        return False
    return origin in _ALLOWED_ORIGINS or origin in extra_origins or bool(_ORIGIN_RE.match(origin))


def _check_rate(ip: str, per_minute: int) -> tuple[bool, int]:
    if per_minute <= 0:
        return True, 0
    now = time.monotonic()
    with _RATE_LOCK:
        q = _RATE_HITS[ip]
        while q and now - q[0] >= 60.0:
            q.popleft()
        if len(q) >= per_minute:
            retry = max(1, int(60.0 - (now - q[0])))
            return False, retry
        q.append(now)
    return True, 0


def make_handler(token: str, extra_origins: set[str], rate_limit: int, allow_local_no_auth: bool = False):
    class EchoVoiceHandler(BaseHTTPRequestHandler):
        protocol_version = 'HTTP/1.1'

        def log_message(self, fmt, *args):
            print(f'[EchoWebVoice] {self.address_string()} {fmt % args}', flush=True)

        def _cors_headers(self):
            origin = self.headers.get('Origin', '').strip()
            headers = {}
            if _allow_origin(origin, extra_origins):
                headers['Access-Control-Allow-Origin'] = origin
                headers['Vary'] = 'Origin'
                headers['Access-Control-Allow-Methods'] = 'GET, POST, OPTIONS'
                headers['Access-Control-Allow-Headers'] = 'Content-Type, Authorization'
                headers['Access-Control-Expose-Headers'] = 'X-Echo-Persona, X-Echo-Tempo, X-Echo-Emotion, X-Echo-Cached'
                if self.headers.get('Access-Control-Request-Private-Network', '').lower() == 'true':
                    headers['Access-Control-Allow-Private-Network'] = 'true'
            return headers

        def _send_json(self, status: int, payload: dict, extra: dict | None = None):
            body = json.dumps(payload, ensure_ascii=False).encode('utf-8')
            if status >= 400:
                self.close_connection = True
            self.send_response(status)
            for k, v in self._cors_headers().items():
                self.send_header(k, v)
            if extra:
                for k, v in extra.items():
                    self.send_header(k, v)
            if status >= 400:
                self.send_header('Connection', 'close')
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Cache-Control', 'no-store')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def _send_wav(self, data: bytes, persona: str, cached: bool, tempo_hdr: str = 'native', emotion: str = ''):
            self.send_response(200)
            for k, v in self._cors_headers().items():
                self.send_header(k, v)
            self.send_header('Content-Type', 'audio/wav')
            self.send_header('Cache-Control', 'no-store')
            self.send_header('X-Echo-Persona', persona)
            self.send_header('X-Echo-Cached', '1' if cached else '0')
            if tempo_hdr:
                self.send_header('X-Echo-Tempo', tempo_hdr)
            if emotion:
                self.send_header('X-Echo-Emotion', emotion)
            self.send_header('Content-Length', str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def _is_direct_loopback(self) -> bool:
            if self.client_address[0] not in ('127.0.0.1', '::1'):
                return False
            for h in ('CF-Connecting-IP', 'Cf-Ray', 'X-Forwarded-For', 'X-Forwarded-Host', 'Forwarded'):
                if self.headers.get(h):
                    return False
            host = (self.headers.get('Host') or '').strip().lower()
            return host.startswith(('127.0.0.1:', 'localhost:', '[::1]:')) or host in ('127.0.0.1', 'localhost', '[::1]')

        def _check_auth(self) -> bool:
            if not token:
                return True
            auth = self.headers.get('Authorization', '').strip()
            if auth:
                return hmac.compare_digest(auth, f'Bearer {token}')
            return allow_local_no_auth and self._is_direct_loopback()

        def do_OPTIONS(self):
            self.send_response(204)
            for k, v in self._cors_headers().items():
                self.send_header(k, v)
            self.send_header('Content-Length', '0')
            self.end_headers()

        def do_GET(self):
            path = self.path.split('?', 1)[0].rstrip('/') or '/'
            if path in ('/health', '/'):
                self._send_json(200, {
                    'ok': True,
                    'provider': 'echo_persona_ja',
                    'device': 'cuda' if ps.USE_CUDA else 'cpu',
                    'half': bool(ps.USE_HALF),
                    'personas': _installed_personas(),
                    'auth_required': bool(token),
                    'features': ['emotion', 'native_tempo'],
                })
                return
            self._send_json(404, {'error': 'not found'})

        def do_POST(self):
            path = self.path.split('?', 1)[0].rstrip('/')
            if path not in ('/tts', '/v1/audio/speech', '/audio/speech'):
                self._send_json(404, {'error': 'unsupported endpoint'})
                return
            if not self._check_auth():
                self._send_json(401, {'error': 'invalid or missing bearer token'})
                return
            client_ip = (
                self.headers.get('CF-Connecting-IP')
                or self.headers.get('X-Forwarded-For', '').split(',')[0].strip()
                or self.client_address[0]
            )
            ok, retry = _check_rate(client_ip, rate_limit)
            if not ok:
                self._send_json(429, {'error': 'rate limit exceeded'}, {'Retry-After': str(retry)})
                return
            try:
                length = int(self.headers.get('Content-Length', '0'))
            except ValueError:
                length = 0
            if length <= 0 or length > 32768:
                self._send_json(400, {'error': 'invalid request body size'})
                return
            try:
                payload = json.loads(self.rfile.read(length).decode('utf-8'))
            except Exception:
                self._send_json(400, {'error': 'invalid JSON'})
                return
            if not isinstance(payload, dict):
                self._send_json(400, {'error': 'JSON object required'})
                return

            raw_text = str(payload.get('text') if 'text' in payload else payload.get('input') or '')
            clean, inline_emo = _clean_text(raw_text)
            if not clean:
                self._send_json(400, {'error': 'empty text'})
                return
            who = _resolve_persona(payload)
            if who not in _installed_personas():
                self._send_json(422, {'error': f'persona voice model not installed: {who}', 'reason': 'persona_voice_unavailable'})
                return
            req_emo = str(payload.get('emotion') or '').strip().lower()
            emotion = req_emo if req_emo in _ALLOWED_EMOTIONS else inline_emo

            if not emotion:
                cached, tempo_hdr = _find_cached_wav(who, raw_text, clean)
                if cached is not None:
                    self._send_wav(cached, who, True, tempo_hdr=tempo_hdr)
                    return

            tempo = 0.95 if who == 'claude' else 1.0
            style = ps._select_voice_style(who, ps._normalize_ja_readings(clean), emotion)
            t0 = time.perf_counter()
            try:
                with _SYNTH_LOCK:
                    wav = ps.speak(who, clean, emotion=emotion, tempo=tempo)
            except Exception as exc:
                self._send_json(500, {'error': f'synthesis failed: {exc}'})
                return
            dt = time.perf_counter() - t0
            print(f'[EchoWebVoice] synth {who}/{style} ({len(clean)}ch) in {dt:.2f}s', flush=True)
            self._send_wav(wav, who, False, tempo_hdr='native', emotion=style)

    return EchoVoiceHandler


def main():
    parser = argparse.ArgumentParser(description='Project ECHO dual-persona Japanese TTS HTTP bridge')
    parser.add_argument('-a', '--host', default='127.0.0.1', choices=('127.0.0.1', 'localhost', '::1'))
    parser.add_argument('-p', '--port', type=int, default=9880)
    parser.add_argument('--token', default=os.environ.get('ECHO_WEB_VOICE_TOKEN', ''))
    parser.add_argument('--rate-limit', type=int, default=40, help='Max requests per minute per IP (0 = unlimited)')
    parser.add_argument('--allow-origin', action='append', default=[])
    parser.add_argument('--allow-local-no-auth', action='store_true', default=True, help='Allow direct same-PC loopback requests without Bearer token')
    parser.add_argument('--strict-local-auth', action='store_true', help='Require Bearer token even on direct loopback requests')
    parser.add_argument('--warm', default='claude', choices=('none', 'claude', 'kurisu', 'gpt', 'all'))
    args = parser.parse_args()

    extra_origins = {o.strip() for o in args.allow_origin if o and o.strip()}
    allow_local = bool(args.allow_local_no_auth) and not bool(args.strict_local_auth)
    server = ThreadingHTTPServer((args.host, args.port), make_handler(args.token.strip(), extra_origins, args.rate_limit, allow_local))

    def _bg_warm():
        targets = tuple(_installed_personas()) if args.warm == 'all' else (() if args.warm == 'none' else (args.warm,))
        for who in targets:
            try:
                with _SYNTH_LOCK:
                    ps.warm_voice(who)
                print(f'[EchoWebVoice] warmed {who} on {"cuda" if ps.USE_CUDA else "cpu"}', flush=True)
            except Exception as exc:
                print(f'[EchoWebVoice] warm {who} failed: {exc}', file=sys.stderr, flush=True)

    threading.Thread(target=_bg_warm, daemon=True).start()
    print(f'[EchoWebVoice] listening on http://{args.host}:{args.port} (device={"cuda" if ps.USE_CUDA else "cpu"}, auth={bool(args.token.strip())})', flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == '__main__':
    main()
