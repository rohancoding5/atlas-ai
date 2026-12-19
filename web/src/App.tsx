import { Button, Menu, ScrollArea, SegmentedControl, Toolbar, ToolbarTitle } from "glisse";
import { AnimatePresence, motion } from "motion/react";
import { useCallback, useEffect, useRef, useState } from "react";
import glyph from "./assets/glyph.png";
import { send, setOverlay, useAtlas, useOverlay, type Persona } from "./bridge";
import { Composer } from "./Composer";
import { Icons } from "./icons";
import { LiveSearch, type Hit } from "./liquid/LiveSearch";
import { dissolve } from "./liquid/dust";
import { SettingsModal, SetupSheet, TasksSheet } from "./Overlays";
import { VoiceIsland } from "./liquid/Voice";
import { Transcript, type TranscriptHandle } from "./Transcript";

const panelSpring = { type: "spring", stiffness: 520, damping: 42 } as const;

function Handle({ visible, busy }: { visible: boolean; busy: boolean }) {
  return (
    <motion.div
      className="handle"
      data-busy={busy || undefined}
      initial={false}
      animate={{ opacity: visible ? 1 : 0, x: visible ? 0 : 12, scaleY: visible ? 1 : 0.6 }}
      transition={panelSpring}
      aria-hidden="true"
    >
      <span className="handle-light" />
    </motion.div>
  );
}

export function App() {
  const s = useAtlas();
  const overlay = useOverlay();
  useEffect(() => {
    document.documentElement.dataset.persona = s.persona;
  }, [s.persona]);
  const [searchOpen, setSearchOpen] = useState(false);
  const [query, setQuery] = useState("");
  const [away, setAway] = useState(false);
  const [scroller, setScroller] = useState<HTMLDivElement | null>(null);
  const transcript = useRef<TranscriptHandle>(null);
  const pendingJump = useRef<string | null>(null);

  useEffect(() => send("ready"), []);
  useEffect(() => send("hold", { key: "search", on: searchOpen }), [searchOpen]);
  useEffect(() => {
    if (!s.expanded) setSearchOpen(false);
  }, [s.expanded]);

  useEffect(() => {
    if (pendingJump.current) {
      transcript.current?.jumpTo(pendingJump.current);
      pendingJump.current = null;
    }
  }, [s.persona]);

  const pick = (hit: Hit) => {
    setSearchOpen(false);
    setQuery("");
    if (hit.persona !== s.persona) {
      pendingJump.current = hit.msg.id;
      send("persona", { persona: hit.persona });
    } else transcript.current?.jumpTo(hit.msg.id);
  };

  const clear = async () => {
    await dissolve([...document.querySelectorAll<HTMLElement>(".transcript .msg")]);
    send("clear");
  };

  const onScrolledAway = useCallback((v: boolean) => setAway(v), []);
  const busy = s.thinking || s.streaming || s.listening || s.speaking;
  const messages = s.messages[s.persona];
  const engineOk = s.setup.ollama === "running" && s.setup.text.installed;
  const agentWorking = Object.values(s.messages).some((list) => list.some((m) => m.pending));
  const subtitle = engineOk
    ? s.listening
      ? "Listening"
      : s.speaking
        ? "Speaking"
        : s.thinking || s.streaming
          ? "Thinking"
          : agentWorking
            ? "Working in your apps"
            : "On this Mac"
    : s.setup.ollama === "checking"
      ? "Starting"
      : "Needs setup";

  return (
    <div className="stage" data-persona={s.persona} style={{ "--glyph": `url(${glyph})` } as React.CSSProperties}>
      <Handle visible={!s.expanded && s.voice.state === "idle"} busy={busy} />
      <VoiceIsland />
      <motion.main
        className="panel"
        data-dim={overlay != null || undefined}
        initial={false}
        animate={{ x: s.expanded ? 0 : 36, opacity: s.expanded ? 1 : 0, scale: s.expanded ? 1 : 0.97 }}
        transition={panelSpring}
        aria-hidden={!s.expanded}
      >
        <div className="panel-bg">
        </div>

        <header className="head">
          <Toolbar
            aria-label="Atlas AI"
            items={[
              <img key="logo" className="brand" src={glyph} alt="" />,
              <AnimatePresence key="title" initial={false}>
                {!searchOpen && (
                  <motion.div initial={{ opacity: 0, x: -6 }} animate={{ opacity: 1, x: 0 }} exit={{ opacity: 0, x: -6 }} transition={{ duration: 0.16 }}>
                    <ToolbarTitle
                      title="Atlas AI"
                      subtitle={
                        <button type="button" className="subtitle" data-ok={engineOk || undefined} onClick={() => !engineOk && setOverlay("setup")}>
                          <span className="status-dot" />
                          {subtitle}
                        </button>
                      }
                    />
                  </motion.div>
                )}
              </AnimatePresence>,
              "spacer",
              <LiveSearch
                key="search"
                open={searchOpen}
                onOpenChange={(o) => {
                  setSearchOpen(o);
                  if (!o) setQuery("");
                }}
                query={query}
                onQueryChange={setQuery}
                messages={s.messages}
                onPick={pick}
              />,
              <Menu
                key="menu"
                aria-label="More"
                items={[
                  { label: "Settings", icon: <Icons.gear />, onSelect: () => setOverlay("settings") },
                  { label: "Setup", icon: <Icons.wrench />, onSelect: () => setOverlay("setup") },
                  { label: "Tasks", icon: <Icons.list />, onSelect: () => setOverlay("tasks") },
                  { label: s.wakeActive ? "Pause wake words" : "Listen for wake words", icon: <Icons.wave />, onSelect: () => send("wake", { on: !s.wakeActive }) },
                  "separator",
                  { label: "Clear conversation", icon: <Icons.trash />, destructive: true, disabled: !messages.length, onSelect: clear },
                ]}
              />,
            ]}
          />
          <SegmentedControl
            className="personas"
            aria-label="Assistant"
            value={s.persona}
            onValueChange={(v) => send("persona", { persona: v as Persona })}
            items={[
              { value: "rex", label: "Rex" },
              { value: "atlas", label: "Atlas" },
            ]}
          />
        </header>

        <ScrollArea className="scroll" bar={118} foot={84} ref={setScroller}>
          <Transcript
            ref={transcript}
            persona={s.persona}
            messages={messages}
            thinking={s.thinking && !s.streaming}
            streaming={s.streaming}
            highlight={searchOpen ? query : ""}
            onScrolledAway={onScrolledAway}
            scroller={scroller}
          />
        </ScrollArea>

        <AnimatePresence>
          {away && messages.length > 0 && (
            <motion.div
              className="to-end"
              initial={{ opacity: 0, y: 10, scale: 0.8 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              exit={{ opacity: 0, y: 10, scale: 0.8 }}
              transition={{ type: "spring", stiffness: 500, damping: 30 }}
            >
              <Button size="sm" icon={<Icons.arrowDown />} aria-label="Jump to latest" onClick={() => transcript.current?.scrollToEnd()} />
            </motion.div>
          )}
        </AnimatePresence>

        <Composer />
      </motion.main>
      <SetupSheet />
      <SettingsModal />
      <TasksSheet />
    </div>
  );
}
