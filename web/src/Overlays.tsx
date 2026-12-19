import { Button, Checkbox, Glass, Input, Modal, Progress, Select, Sheet, Slider, Switch } from "glisse";
import { AnimatePresence, motion } from "motion/react";
import { useState } from "react";
import { send, setOverlay, useAtlas, useOverlay, type ModelInfo, type Perm } from "./bridge";
import { Icons } from "./icons";
import { ElasticSlider } from "./liquid/ElasticSlider";
import { HoldToDelete } from "./liquid/HoldToDelete";
import { dissolve } from "./liquid/dust";

const voiceName = (id: string) => {
  const name = id.replace(/^[a-z]{2}_/, "");
  return name.charAt(0).toUpperCase() + name.slice(1);
};

function Row({ title, detail, children }: { title: string; detail?: React.ReactNode; children?: React.ReactNode }) {
  return (
    <div className="row">
      <div className="row-text">
        <span className="row-title">{title}</span>
        {detail && <span className="row-detail">{detail}</span>}
      </div>
      {children && <div className="row-control">{children}</div>}
    </div>
  );
}

function Status({ ok, children }: { ok: boolean; children: React.ReactNode }) {
  return (
    <span className="status" data-ok={ok || undefined}>
      <span className="status-dot" />
      {children}
    </span>
  );
}

function ModelRow({ which, info, engineUp, tagline }: { which: "text" | "vision" | "agent"; info: ModelInfo; engineUp: boolean; tagline: string }) {
  const pulling = info.progress != null;
  return (
    <div className="model">
      <Row
        title={which === "text" ? "Chat model" : which === "vision" ? "Vision model" : "Agent model"}
        detail={
          <>
            {tagline} <span className="mono">{info.name}</span>, {info.size}
          </>
        }
      >
        {info.installed ? (
          <Status ok>Installed</Status>
        ) : (
          <Button size="sm" variant={which === "text" ? "filled" : "glass"} loading={pulling} disabled={!engineUp || pulling} onClick={() => send("pull", { model: which })}>
            {pulling ? `${Math.round((info.progress ?? 0) * 100)}%` : "Download"}
          </Button>
        )}
      </Row>
      {pulling && <Progress aria-label={`Downloading ${info.name}`} value={info.progress ?? 0} />}
    </div>
  );
}

function permLabel(p: Perm) {
  return p === "granted" ? "Allowed" : p === "denied" ? "Open Settings" : "Allow";
}

export function SetupSheet() {
  const s = useAtlas();
  const open = useOverlay() === "setup";
  const st = s.setup;
  const engineUp = st.ollama === "running";
  const ready = engineUp && st.text.installed;

  const finish = () => {
    send("setupDone");
    setOverlay(null);
  };

  return (
    <Sheet
      open={open}
      onOpenChange={(o) => !o && finish()}
      title="Set up Atlas AI"
      action={
        <Button size="sm" variant={ready ? "filled" : "glass"} onClick={finish}>
          {ready ? "Done" : "Later"}
        </Button>
      }
     
    >
      <div className="sheet-body">
        <p className="lede">
          Built for Macs with {st.tier} GB of memory. Every model runs on this Mac, and nothing you say or show is sent anywhere.
        </p>

        <h3 className="group-label">Engine</h3>
        <div className="group">
          <Row
            title="Ollama"
            detail={
              st.ollama === "running"
                ? "Running locally"
                : st.ollama === "notRunning"
                  ? "Installed, not running"
                  : st.ollama === "notInstalled"
                    ? "The free local engine that runs the models"
                    : "Checking"
            }
          >
            {st.ollama === "running" ? (
              <Status ok>Running</Status>
            ) : st.ollama === "notRunning" ? (
              <Button size="sm" variant="filled" onClick={() => send("startOllama")}>
                Start
              </Button>
            ) : st.ollama === "notInstalled" ? (
              <Button size="sm" variant="filled" onClick={() => send("openOllamaDownload")}>
                Get Ollama
              </Button>
            ) : null}
          </Row>
          <ModelRow
            which="text"
            info={st.text}
            engineUp={engineUp}
            tagline={st.visionIsChat ? "Answers questions and reads your screen." : "Answers Rex and Jarvis, fast."}
          />
          {!st.visionIsChat && <ModelRow which="vision" info={st.vision} engineUp={engineUp} tagline="Lets Atlas see your screen." />}
          {st.onCPU && (
            <Row title="Running slowly" detail="Ollama is using the processor instead of the graphics chip. A restart fixes it.">
              <Button size="sm" variant="filled" onClick={() => send("restartOllama")}>
                Restart
              </Button>
            </Row>
          )}
          {st.error && <p className="error">{st.error}</p>}
        </div>

        <h3 className="group-label">Agent</h3>
        <div className="group">
          <Row
            title="OpenClaw"
            detail={
              st.openclaw === "ready"
                ? "Works in your apps: opens and drives them, runs commands, reads pages."
                : st.openclaw === "notInstalled"
                  ? "Lets Atlas work in your apps. Setup runs in Terminal so you can watch each step."
                  : "Starting on this Mac"
            }
          >
            {st.openclaw === "ready" ? (
              <Status ok>Running</Status>
            ) : st.openclaw === "notInstalled" ? (
              <Button size="sm" variant="filled" disabled={!engineUp} onClick={() => send("openclawSetup")}>
                Set up
              </Button>
            ) : (
              <Status ok={false}>Starting</Status>
            )}
          </Row>
          {!st.agentIsChat && (
            <ModelRow which="agent" info={st.agent} engineUp={engineUp} tagline="Plans and carries out app tasks for OpenClaw." />
          )}
        </div>

        <h3 className="group-label">Permissions</h3>
        <div className="group">
          <Row title="Microphone and speech" detail="For push to talk and the wake words Rex, Atlas and Jarvis.">
            {st.voice === "granted" ? (
              <Status ok>Allowed</Status>
            ) : (
              <Button size="sm" onClick={() => send("requestVoice")}>
                {permLabel(st.voice)}
              </Button>
            )}
          </Row>
          <Row title="Screen" detail="So Atlas can look when you ask about your screen.">
            {st.screen === "granted" ? (
              <Status ok>Allowed</Status>
            ) : (
              <Button size="sm" onClick={() => send("requestScreen")}>
                {permLabel(st.screen)}
              </Button>
            )}
          </Row>
        </div>
        <p className="foot-note">Say "Rex", "Atlas" or "Jarvis" followed by what you need, any time.</p>
      </div>
    </Sheet>
  );
}

export function SettingsModal() {
  const s = useAtlas();
  const open = useOverlay() === "settings";
  const set = (key: string, value: unknown) => send("setting", { key, value });

  const clearAll = async () => {
    await dissolve([...document.querySelectorAll<HTMLElement>(".transcript .msg")]);
    send("clear");
  };

  return (
    <Modal size="sm" open={open} onOpenChange={(o) => !o && setOverlay(null)} title="Settings" className="settings">
      <div className="settings-body">
        <h3 className="group-label">Voice</h3>
        <div className="group">
          <Row title="Speaking voice" detail={s.neural ? "Neural voice, on this Mac" : "System voice. Run setup for the neural voice."}>
            {s.settings.voices.length > 0 && (
              <Select
                size="sm"
                aria-label="Speaking voice"
                value={s.settings.voice}
                onValueChange={(v) => set("voice", v)}
                items={s.settings.voices.map((v) => ({ value: v, label: voiceName(v) }))}
              />
            )}
          </Row>
          <div className="row row-stack">
            <div className="row-text">
              <span className="row-title">Volume</span>
            </div>
            <ElasticSlider
              label="Voice volume"
              value={s.settings.volume}
              onChange={(v) => set("volume", v)}
              marks={[0.5]}
              startIcon={<Icons.volumeLow />}
              endIcon={<Icons.volumeHigh />}
            />
            <Button size="sm" icon={<Icons.speak />} onClick={() => send("testVoice")}>
              Test voice
            </Button>
          </div>
        </div>

        <h3 className="group-label">Wake words</h3>
        <div className="group">
          <Row title="Listen for Rex, Atlas and Jarvis" detail="Hands free, on device.">
            <Switch aria-label="Listen for wake words" checked={s.wakeActive} onCheckedChange={(on) => send("wake", { on })} />
          </Row>
          <div className="row row-stack">
            <div className="row-text">
              <span className="row-title">Wait for a command</span>
              <span className="row-detail">{s.settings.wakeTimeout} seconds after the wake word</span>
            </div>
            <Slider aria-label="Seconds to wait for a command" min={3} max={15} step={1} value={s.settings.wakeTimeout} onValueChange={(v) => set("wakeTimeout", v)} />
          </div>
        </div>

        <h3 className="group-label">Safety</h3>
        <div className="group">
          <Row title="Shell commands" detail="Let voice commands run Terminal commands. Each one asks you first.">
            <Switch aria-label="Allow shell commands" checked={s.settings.shell} onCheckedChange={(on) => set("shell", on)} />
          </Row>
        </div>

        <h3 className="group-label">Conversation</h3>
        <div className="group">
          <Row title={`Clear the ${s.persona === "rex" ? "Rex" : "Atlas"} conversation`} detail="Can't be undone.">
            <HoldToDelete label="Hold to clear" onConfirm={clearAll} disabled={!s.messages[s.persona].length} />
          </Row>
          <Row title="Engine and permissions">
            <Button size="sm" icon={<Icons.wrench />} onClick={() => setOverlay("setup")}>
              Open setup
            </Button>
          </Row>
        </div>
        <p className="foot-note">Atlas AI 2.0. Runs entirely on this Mac.</p>
      </div>
    </Modal>
  );
}

export function TasksSheet() {
  const s = useAtlas();
  const open = useOverlay() === "tasks";
  const [draft, setDraft] = useState("");
  const add = () => {
    if (!draft.trim()) return;
    send("taskAdd", { text: draft.trim() });
    setDraft("");
  };
  const left = s.tasks.filter((t) => !t.done).length;

  return (
    <Sheet open={open} onOpenChange={(o) => !o && setOverlay(null)} title="Tasks" closeButton>
      <div className="sheet-body">
        <Input
          aria-label="New task"
          placeholder="Add a task"
          value={draft}
          onValueChange={setDraft}
          onKeyDown={(e) => e.key === "Enter" && add()}
          trailing={draft.trim() ? <Button size="sm" variant="filled" onClick={add}>Add</Button> : undefined}
        />
        <p className="lede">{s.tasks.length ? `${left} to do` : "Nothing yet. Say \"Jarvis, add a task\" or type one above."}</p>
        <div className="tasks">
          <AnimatePresence initial={false}>
            {s.tasks.map((t) => (
              <motion.div
                key={t.id}
                layout
                initial={{ opacity: 0, y: -8, scale: 0.97 }}
                animate={{ opacity: 1, y: 0, scale: 1 }}
                exit={{ opacity: 0, x: 40, transition: { duration: 0.2 } }}
                transition={{ type: "spring", stiffness: 420, damping: 32 }}
              >
                <Glass className="task" data-done={t.done || undefined}>
                  <label className="task-label">
                    <Checkbox checked={t.done} onCheckedChange={() => send("taskToggle", { id: t.id })} />
                    <span>{t.text}</span>
                  </label>
                  <Button size="sm" icon={<Icons.trash />} aria-label={`Delete ${t.text}`} onClick={() => send("taskRemove", { id: t.id })} />
                </Glass>
              </motion.div>
            ))}
          </AnimatePresence>
        </div>
      </div>
    </Sheet>
  );
}
