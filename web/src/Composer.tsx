import { Button, Input, Switch } from "glisse";
import { AnimatePresence, motion } from "motion/react";
import { useEffect, useRef, useState } from "react";
import { onFocusRequest, send, useAtlas } from "./bridge";
import { Icons } from "./icons";
import { RecordingBar, useVoiceNote } from "./liquid/VoiceNote";
import { VoiceBar } from "./liquid/Voice";

export function Composer() {
  const s = useAtlas();
  const [draft, setDraft] = useState("");
  const wrap = useRef<HTMLDivElement>(null);
  const busy = s.thinking || s.streaming || s.speaking;
  const voice = useVoiceNote({
    start: () => send("voiceStart"),
    stop: () => send("voiceStop"),
    cancel: () => send("voiceCancel"),
  });
  const recording = voice.mode !== "idle";
  const voiceActive = !recording && s.voice.state !== "idle";

  useEffect(() => onFocusRequest(() => wrap.current?.querySelector("input")?.focus()), []);
  useEffect(() => {
    if (!s.listening && voice.mode === "locked") {
      const t = setTimeout(() => !s.listening && voice.mode === "locked" && voice.cancel(), 1500);
      return () => clearTimeout(t);
    }
  }, [s.listening, voice.mode]);

  const submit = () => {
    const text = draft.trim();
    if (!text) return;
    send("send", { text });
    setDraft("");
  };

  const placeholder = s.persona === "rex" ? "Ask Rex anything" : "Ask Atlas about your screen";

  return (
    <div className="composer" ref={wrap}>
      <AnimatePresence initial={false}>
        {s.persona === "atlas" && !recording && (
          <motion.label
            className="screen-toggle"
            initial={{ opacity: 0, height: 0 }}
            animate={{ opacity: 1, height: 30 }}
            exit={{ opacity: 0, height: 0 }}
            transition={{ type: "spring", stiffness: 400, damping: 34 }}
          >
            <span className="screen-toggle-icon">
              <Icons.eye />
            </span>
            Look at my screen when I send
            <Switch aria-label="Include screen" checked={s.attachScreen} onCheckedChange={(on) => send("attachScreen", { on })} />
          </motion.label>
        )}
      </AnimatePresence>
      <div className="composer-row">
        <motion.div layout className="composer-main" transition={{ type: "spring", stiffness: 420, damping: 34 }}>
          <AnimatePresence initial={false} mode="popLayout">
            {recording ? (
              <motion.div
                key="rec"
                className="composer-slot"
                initial={{ opacity: 0, scale: 0.94 }}
                animate={{ opacity: 1, scale: 1 }}
                exit={{ opacity: 0, scale: 0.96 }}
                transition={{ type: "spring", stiffness: 420, damping: 30 }}
              >
                <RecordingBar transcript={s.transcript} mode={voice.mode as "hold" | "locked"} dragX={voice.dragX} hot={voice.hot} onCancel={voice.cancel} />
              </motion.div>
            ) : voiceActive ? (
              <motion.div
                key="voice"
                className="composer-slot"
                initial={{ opacity: 0, scale: 0.94 }}
                animate={{ opacity: 1, scale: 1 }}
                exit={{ opacity: 0, scale: 0.94 }}
                transition={{ type: "spring", stiffness: 420, damping: 30 }}
              >
                <VoiceBar />
              </motion.div>
            ) : (
              <motion.div
                key="input"
                className="composer-slot"
                initial={{ opacity: 0, scale: 0.96 }}
                animate={{ opacity: 1, scale: 1 }}
                exit={{ opacity: 0, scale: 0.94 }}
                transition={{ type: "spring", stiffness: 420, damping: 30 }}
              >
                <Input
                  aria-label="Message"
                  size="lg"
                  placeholder={placeholder}
                  value={draft}
                  onValueChange={setDraft}
                  onFocus={() => send("hold", { key: "typing", on: true })}
                  onBlur={() => send("hold", { key: "typing", on: draft.trim().length > 0 })}
                  onKeyDown={(e) => {
                    if (e.key === "Enter" && !e.shiftKey && !e.nativeEvent.isComposing) {
                      e.preventDefault();
                      submit();
                    }
                  }}
                />
              </motion.div>
            )}
          </AnimatePresence>
        </motion.div>
        <motion.div
          className="mic-wrap"
          data-recording={recording || undefined}
          onPointerDown={voice.onPointerDown}
          onPointerMove={voice.onPointerMove}
          onPointerUp={voice.onPointerUp}
          onPointerCancel={voice.onPointerUp}
          animate={{ scale: voice.mode === "hold" ? 1.12 : 1 }}
          transition={{ type: "spring", stiffness: 500, damping: 22 }}
        >
          <Button
            size="lg"
            icon={recording ? <Icons.send /> : <Icons.mic />}
            aria-label={recording ? "Send voice message" : "Hold to talk, or tap to keep listening"}
            tint={recording ? "#ff5a4f" : undefined}
          />
          {recording && <span className="mic-ring" aria-hidden="true" />}
        </motion.div>
        <AnimatePresence initial={false} mode="popLayout">
          {!recording && !voiceActive && (busy || draft.trim()) && (
            <motion.div
              key={busy ? "stop" : "send"}
              initial={{ opacity: 0, scale: 0.4, rotate: -30 }}
              animate={{ opacity: 1, scale: 1, rotate: 0 }}
              exit={{ opacity: 0, scale: 0.4 }}
              transition={{ type: "spring", stiffness: 520, damping: 26 }}
            >
              {busy ? (
                <Button size="lg" icon={<Icons.stop />} aria-label="Stop" onClick={() => send("stop")} />
              ) : (
                <Button size="lg" variant="filled" icon={<Icons.send />} aria-label="Send" onClick={submit} />
              )}
            </motion.div>
          )}
        </AnimatePresence>
      </div>
    </div>
  );
}
