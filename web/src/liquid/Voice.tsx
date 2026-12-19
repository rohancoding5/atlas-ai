import { Button, Glass } from "glisse";
import { AnimatePresence, motion } from "motion/react";
import { send, useAtlas, type VoiceState } from "../bridge";
import { Icons } from "../icons";
import { Waveform } from "./VoiceNote";

function Breathing({ count = 16, calm = false }: { count?: number; calm?: boolean }) {
  return (
    <div className="breath" aria-hidden="true">
      {Array.from({ length: count }, (_, i) => (
        <motion.span
          key={i}
          className="breath-bar"
          animate={{
            scaleY: calm
              ? [0.2, 0.35 + ((i * 29) % 30) / 100, 0.2]
              : [0.25, 0.5 + ((i * 37) % 50) / 100, 0.3, 0.85 - ((i * 13) % 40) / 100, 0.25],
          }}
          transition={{ duration: (calm ? 1.6 : 1.1) + (i % 5) * 0.13, repeat: Infinity, ease: "easeInOut", delay: (i % 7) * 0.06 }}
        />
      ))}
    </div>
  );
}

function Dots() {
  return (
    <div className="dots" aria-hidden="true">
      {[0, 1, 2].map((i) => (
        <motion.span
          key={i}
          className="dot"
          animate={{ y: [0, -4, 0], opacity: [0.45, 1, 0.45] }}
          transition={{ duration: 0.9, repeat: Infinity, delay: i * 0.14, ease: "easeInOut" }}
        />
      ))}
    </div>
  );
}

export function VoiceVisual({ state, live }: { state: VoiceState; live: boolean }) {
  if (state === "thinking") return <Dots />;
  if (state === "speaking") return <Breathing />;
  return live ? <Waveform active /> : <Breathing calm />;
}

const verb: Record<VoiceState, string> = { idle: "", listening: "Listening", thinking: "Thinking", speaking: "Speaking" };

export function VoiceIsland() {
  const s = useAtlas();
  const active = !s.expanded && s.voice.state !== "idle";
  return (
    <AnimatePresence>
      {active && (
        <motion.div
          className="island-pos"
          initial={{ opacity: 0, x: 40, scaleX: 0.2 }}
          animate={{ opacity: 1, x: 0, scaleX: 1 }}
          exit={{ opacity: 0, x: 40, scaleX: 0.2 }}
          transition={{ type: "spring", stiffness: 380, damping: 30 }}
        >
          <Glass className="island" tint={s.persona === "atlas" && s.voice.label === "Atlas" ? "#3d86ff" : undefined}>
            <span className="island-name">{s.voice.label}</span>
            <span className="island-state">
              {s.listening && s.transcript ? <span className="island-words">{s.transcript}</span> : <VoiceVisual state={s.voice.state} live={s.listening} />}
            </span>
          </Glass>
        </motion.div>
      )}
    </AnimatePresence>
  );
}

export function VoiceBar() {
  const s = useAtlas();
  return (
    <Glass className="voicebar">
      <span className="voicebar-label">
        <strong>{s.voice.label}</strong> {verb[s.voice.state].toLowerCase()}
      </span>
      <span className="voicebar-visual">
        {s.listening && s.transcript ? <span className="island-words">{s.transcript}</span> : <VoiceVisual state={s.voice.state} live={s.listening} />}
      </span>
      <Button size="sm" icon={<Icons.stop />} aria-label="Stop" onClick={() => send("voiceCancelAll")} />
    </Glass>
  );
}
