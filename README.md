# Atlas AI

A private assistant for the Mac. It docks to the edge of your screen, runs on local models through Ollama, can look at your screen when you ask, and talks back.

You can download a ready build from [rohanseth.pages.dev/atlas](https://rohanseth.pages.dev/atlas).

## Why this exists

I wanted an assistant that was always one hover away but never sent what I typed, said or saw anywhere. Most assistants need an account and a cloud model. Atlas runs everything on your own Mac, so it works offline and nothing leaves the machine.

## What it does

- **Rex** is the chat mode. Answers stream in with markdown and code blocks, and there is a Stop button.
- **Atlas** looks at the display under your cursor and answers about it, like "read this" or "what is this error". It only looks when you ask.
- **Jarvis** is the voice mode. Say "Hey Jarvis" and it answers out loud.
- **Quick actions** like "open Calculator", "play my music" or "turn it down" happen right away.
- **Agent tasks** go to OpenClaw, a local agent that runs commands and drives apps while you keep chatting. Every command is shown to you before it runs.
- **Tasks** you add by voice or text show up in a small list.
- **Globe map** shows a place on a holographic globe. Pin placement is still rough.

## Models

Every build is the same app. The only difference is which models it downloads, picked to fit how much memory your Mac has.

| Build | Chat and screen | Agent | Download size |
|---|---|---|---|
| 8 GB | llama3.2:3b and moondream | llama3.2:3b | 3.7 GB |
| 16 GB | gemma3:4b | qwen3:8b | 8.5 GB |
| 32 GB | gemma3:12b | qwen3:14b | 17.4 GB |
| 64 GB | gemma3:27b | qwen3:32b | 37 GB |

The profiles are in `Resources/profiles`.

## Install

1. Install [Ollama](https://ollama.com/download) and open it once.
2. Open the DMG and drag Atlas AI into Applications.
3. Open Atlas AI. The app is signed ad hoc, not notarized, so macOS will block it the first time. Go to System Settings, Privacy and Security, and click Open Anyway.
4. The setup screen checks Ollama and downloads your models with one click. Voice and screen access are only asked for when you click Allow.
5. If you want agent tasks, click Set up next to OpenClaw. It opens Terminal so you can watch each step and needs Node.js 24 or later.

## Build it yourself

You need macOS 14 or later on Apple Silicon, the Xcode command line tools, and Node.js.

```bash
./build.sh
```

This builds the interface in `web`, compiles the Swift app, and writes `dist/Atlas AI.app` plus one DMG per memory tier.

```bash
./build.sh --run
```

This builds the 8 GB version and opens it. To build only some tiers, set `TIERS`, for example `TIERS="16 32" ./build.sh`.

The panel is a React page in `web`, bundled into one HTML file and shown in a transparent web view. The window, voice, screen capture, Ollama and OpenClaw code is Swift in `Sources/AtlasAI`.

Launch flags for screenshots and testing: `--expand --demo --atlas --setup --settings --tasks --orb=<state> --map=<place>`

## Neural voice

Spoken replies use the built in macOS voice. For a nicer neural voice, make a folder at `~/Library/Application Support/Atlas AI/voice/` with a Python `venv` that has `kokoro-onnx` and `soundfile` installed, plus `models/kokoro-v1.0.onnx` and `models/voices-v1.0.bin` from the kokoro-onnx `model-files-v1.0` release.

## Privacy

Conversations and logs are stored in `~/Library/Application Support/Atlas AI`. The app only talks to Ollama and OpenClaw on localhost. There is no account and no telemetry.

## Known limitations

- It is not notarized, because I have not paid for an Apple Developer ID.
- Answers are only as good as the model your Mac can hold. The 8 GB build is quick for everyday questions, and agent tasks on it can take a minute or more.
- Pins on the globe map are approximate.

## License

MIT
