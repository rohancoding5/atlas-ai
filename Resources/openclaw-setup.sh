set -e
AGENT_MODEL="${AGENT_MODEL:-llama3.2:3b}"
export PATH="$HOME/.openclaw/bin:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
[ -s "$HOME/.nvm/nvm.sh" ] && . "$HOME/.nvm/nvm.sh" >/dev/null 2>&1 || true

echo
echo "  Setting up OpenClaw for Atlas AI"
echo "  Local only. Agent model: $AGENT_MODEL"
echo

if ! command -v ollama >/dev/null 2>&1; then
  echo "Ollama is not installed. Install it from https://ollama.com/download, then run setup again."
  exit 1
fi

if ! command -v openclaw >/dev/null 2>&1; then
  echo "1/3  Installing OpenClaw"
  if command -v npm >/dev/null 2>&1 && node -e 'const [a,b]=process.versions.node.split(".").map(Number);process.exit((a===24&&b>=16)||a>=26?0:1)' 2>/dev/null; then
    npm install -g openclaw@latest --allow-scripts=openclaw
  else
    curl -fsSL https://openclaw.ai/install.sh | bash -s -- --no-onboard
  fi
  hash -r
else
  echo "1/3  OpenClaw is already installed"
fi

echo "2/3  Downloading the agent model ($AGENT_MODEL)"
ollama pull "$AGENT_MODEL"

echo "3/3  Connecting OpenClaw to your local Ollama"
openclaw onboard --non-interactive --accept-risk --skip-health \
  --mode local --auth-choice ollama --custom-model-id "$AGENT_MODEL" \
  --gateway-bind loopback --gateway-auth token --no-install-daemon
openclaw config set gateway.http.endpoints.chatCompletions.enabled true

echo
echo "  Done. Go back to Atlas AI: it starts OpenClaw by itself."
echo "  You can close this window."
