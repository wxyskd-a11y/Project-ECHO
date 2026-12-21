# Project ECHO

[中文](README.md) · **English** · [Live Web & Live2D Demo](https://project-echo-254.pages.dev) · [Architecture](docs/architecture.md) · [Spec](docs/spec.md) · [CI Checks](https://github.com/wxyskd-a11y/Project-ECHO/actions)

Project ECHO is an open-source, offline-first personal desktop companion and focus assistant built for Windows, paired with a zero-install web stage. It runs completely offline by default with a focus timer, daily planner, explicit local long-term memory, offline speech synthesis, and optional bring-your-own-model chat. Built-in personas include **Claude** (default) and **Makise Kurisu**, with persona switching preserving running or paused focus timers—the underlying chat engine is model-agnostic and fully controlled by the user.

<img src="docs/desktop.png" width="684" alt="Project ECHO desktop client">

## Highlights

- **Zero-dependency Windows runtime**: Runs natively on Windows PowerShell 5.1 and WPF—download and double-click [start.cmd](start.cmd) with no third-party installers.
- **Offline & privacy by default**: Works out of the box without network access. API keys stay in process memory only (never persisted to disk or the repo), chat history stays in memory and clears on exit, and microphones, auto-TTS, cloud APIs, and bridges are all disabled by default.
- **Dual desktop views**: Switch seamlessly between **Twilight Lounge** (full chat, drawers, focus timer, character stage) and **Signal Station** (compact always-on-top widget) while sharing the same live timer and stage state.
- **Live Web & Live2D preview**: Try the browser edition at [https://project-echo-254.pages.dev](https://project-echo-254.pages.dev) (deployed via Cloudflare Pages from `site/`), featuring dual-persona Live2D Cubism 4/5 models (**Claude** and **Makise Kurisu**) with shared motion controllers, mouse gaze tracking, dual-stance pose transitions, Japanese per-phoneme lip-sync, and optional Workers AI or custom API chat.

## Architecture

Solid lines indicate implemented modules; dashed lines indicate planned roadmap stages.

```mermaid
flowchart LR
    Desktop["Echo Desktop · Windows"] --> Core["Echo Core · Events & Chat"]
    Desktop --> Persona["Echo Persona · Personas"]
    Persona -->|persona data| Core
    Mobile["Echo Mobile · Planned"] -.-> Core
    Robotics["Echo Robotics · Future"] -.-> Core
    Core --> Memory["Echo Memory · Long-Term Memory"]
    Core --> Voice["Echo Voice · Speech"]
```

| Module | Status | Description |
| --- | --- | --- |
| [Echo Core](src/Echo.Core) | Done (M1–M2) | Local rule engine, event routing, focus timer, daily planner, proactive check-ins, and optional OpenAI-compatible SSE streaming chat |
| [Echo Persona](src/Echo.Persona) | Done (M1) | Persona definitions, portrait validation, and local persona preference storage |
| [Echo Desktop](src/Echo.Desktop) | Done (M1–M4) | WPF desktop client (Twilight Lounge & Signal Station), WebView2 Live2D/WebGL stage, and interactive drawers |
| [Echo Memory](src/Echo.Memory) | Done (M3) | Explicit, persona-isolated local long-term memory with search, pinning, atomic writes, and opt-in prompt context injection |
| [Echo Voice](src/Echo.Voice) | Done (M4) | Interruptible offline Windows TTS, push-to-talk dictation, GPT-SoVITS (`api_v2` / `api_v1` / OpenAI TTS) with emotion-matched voice refs, and Live2D lip-sync |
| [Echo Bridge](src/Echo.Bridge) | Optional | Local loopback (`127.0.0.1:6189`) AstrBot / QQ bridge with bidirectional memory sync and lease-protected takeover mode |
| Echo Mobile | Planned (M5) | Device pairing, revocation, and cross-device messaging reusing `Echo Core` events |
| Echo Robotics | Planned (M6) | Simulated hardware expression/state sync protocol followed by physical hardware adapters |

## Quick Start (Windows Desktop)

1. Clone or download this repository on Windows (PowerShell 5.1 + WPF built in).
2. Double-click [start.cmd](start.cmd).
3. Try typing a greeting, starting a 25-minute focus session (`专注 5` / click **Start Focus**), managing today's plan, or switching between Twilight Lounge and Signal Station.

Desktop preferences, daily plans, explicit long-term memory, and non-secret voice/model presets are stored locally under `%LOCALAPPDATA%\EchoDesktop\`. No API keys, bridge tokens, or audio recordings are written to disk.

## Key Capabilities

### Bring-Your-Own Model (M2)
- Supports any OpenAI-compatible `/chat/completions` endpoint with **SSE streaming** (automatic fallback to non-streaming JSON).
- HTTPS-only for remote endpoints; HTTP and empty keys are permitted on loopback (`localhost` / `127.0.0.1`) for local LLMs.
- Supports multiple saved presets (non-secret metadata only) and process environment variables (`ECHO_API_BASE_URL`, `ECHO_MODEL`, `ECHO_API_KEY`, `ECHO_CHAT_MODE=api`).

### Focus Timer, Daily Planner & Restrained Proactive Check-ins
- Focus sessions (1–180 min) integrate directly with today's task list and auto-complete tasks when timers finish naturally.
- Three presence modes (**Silent / Gentle / Active**) with quiet hours (default `23:30–07:30`) and single-nudge throttling—never spams.

### Persona-Isolated Long-Term Memory (M3)
- Explicitly add, tag, search, edit, pin, or delete memories via the Memory drawer or local commands—processed locally at zero token cost.
- Strictly isolated by `PersonaId` in `%LOCALAPPDATA%\EchoDesktop\memory.json` with opt-in bounded context injection for API mode.

### Interruptible Voice & GPT-SoVITS (M4)
- Offline Windows `System.Speech` synthesis and push-to-talk dictation (microphone off by default).
- Supports local **GPT-SoVITS** (`api_v2`, `api_v1`, or OpenAI TTS-compatible endpoints) on both desktop and web, including emotion-matched reference audio (`GsvEmotionRefs`), CPU inference tuning, and a loopback-only CORS launcher ([Start-EchoGsv.ps1](scripts/Start-EchoGsv.ps1) + [gsv_cors_wrapper.py](scripts/gsv_cors_wrapper.py)).
- Real-time Japanese per-phoneme Live2D lip-sync (aligned to SAPI visemes, WAV voice envelopes, or Web Speech boundaries) with instant interruption via Stop, `Esc`, push-to-talk, or sending a new message.

### Dual-Persona Live2D Cubism 4/5 & Procedural WebGL Stage
- Shared motion controller logic between desktop ([src/Echo.Desktop/live2d](src/Echo.Desktop/live2d)) and web ([site/live2d](site/live2d)) supporting both **Claude** (`folded ↔ relaxed`) and **Makise Kurisu** (`folded` crossed-arms `↔ relaxed` hands-down, 4K desktop & 2K web bundles), gaze tracking, camera framing (close-up / medium / full), 16 expressive arm/hand gestures, smooth cross-persona fade transitions, and automatic static fallback when `prefers-reduced-motion` is enabled.

### Optional AstrBot / QQ Loopback Bridge
- Connects an existing local AstrBot + NapCat instance via [astrbot_plugin_echo_bridge](integrations/astrbot_plugin_echo_bridge) on `127.0.0.1:6189` using a local random token—syncing long-term memories bidirectionally and streaming QQ mentions into ECHO, or running headless via [Start-EchoQQBridge.ps1](scripts/Start-EchoQQBridge.ps1).

## Running Tests

All 17 automated test suites run offline on GitHub Actions (`windows-latest`, see [.github/workflows/check.yml](.github/workflows/check.yml)) using mocked clocks, mocked APIs, and mocked speech/bridge backends:

```powershell
# PowerShell core, memory, planner, voice, bridge, and WPF UI tests
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests\Run.ps1

# Live2D / WebGL motion controllers & web chat function tests
node tests/Motion.js
node tests/WebChat.js

# AstrBot bridge plugin tests
python tests/BridgePlugin.py
```

## License

Project ECHO's first-party source code is licensed under the [MIT License](LICENSE).

Third-party libraries bundled for the web preview under `site/live2d/vendor/` (such as PixiJS, pixi-live2d-display, and Live2D Cubism Core) remain subject to their respective licenses. Personal local assets placed under `runtime/` are ignored by Git and never distributed with this repository.
