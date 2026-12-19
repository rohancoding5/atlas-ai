import { Button, ContextMenu, Glass } from "glisse";
import { AnimatePresence, motion } from "motion/react";
import { forwardRef, useEffect, useId, useImperativeHandle, useRef, useState } from "react";
import { send, type Msg, type Persona } from "./bridge";
import { Icons } from "./icons";
import { LiquidCopy } from "./liquid/LiquidCopy";
import { ShareBloom } from "./liquid/ShareBloom";
import { dissolve } from "./liquid/dust";
import { Markdown } from "./markdown";

export interface TranscriptHandle {
  jumpTo: (id: string) => void;
  scrollToEnd: () => void;
}

const anchor = (r: DOMRect) => ({ x: r.left, y: r.top, w: r.width, h: r.height });

function Thinking({ label }: { label: string }) {
  const id = useId().replace(/:/g, "");
  return (
    <motion.div className="msg msg-assistant" initial={{ opacity: 0, y: 8 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }}>
      <Glass className="thinking" aria-label={`${label} is thinking`}>
        <svg width="0" height="0" aria-hidden="true">
          <filter id={id}>
            <feGaussianBlur in="SourceGraphic" stdDeviation="3" result="b" />
            <feColorMatrix in="b" values="1 0 0 0 0  0 1 0 0 0  0 0 1 0 0  0 0 0 18 -7" />
          </filter>
        </svg>
        <div className="thinking-goo" style={{ filter: `url(#${id})` }}>
          {[0, 1, 2].map((i) => (
            <motion.span
              key={i}
              className="thinking-drop"
              animate={{ x: [0, i === 1 ? 0 : i === 0 ? 7 : -7, 0], scale: [1, 1.25, 1] }}
              transition={{ duration: 1.2, repeat: Infinity, ease: "easeInOut", delay: i * 0.12 }}
            />
          ))}
        </div>
        <span className="thinking-label">Thinking</span>
      </Glass>
    </motion.div>
  );
}

function Elapsed({ since }: { since: number }) {
  const [now, setNow] = useState(Date.now());
  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(t);
  }, []);
  return <span className="tabular">{duration((now - since) / 1000)}</span>;
}

function duration(seconds: number) {
  const s = Math.max(0, Math.round(seconds));
  return s < 60 ? `${s}s` : `${Math.floor(s / 60)}m ${String(s % 60).padStart(2, "0")}s`;
}

function source(msg: Msg) {
  if (msg.via === "openclaw") return msg.seconds != null ? `OpenClaw, ${duration(msg.seconds)}` : "OpenClaw";
  if (msg.via === "mac") return "Done on this Mac";
  if (msg.via === "ollama") return "Ollama";
  return null;
}

function Message({
  msg,
  persona,
  live,
  highlight,
  flashing,
  onDelete,
}: {
  msg: Msg;
  persona: Persona;
  live: boolean;
  highlight: string;
  flashing: boolean;
  onDelete: (el: HTMLElement) => void;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const mine = msg.role === "user";
  const copy = () => send("copy", { text: msg.text });
  const items = [
    { label: "Copy", icon: <Icons.copy />, onSelect: copy },
    { label: "Read aloud", icon: <Icons.speak />, onSelect: () => send("speak", { text: msg.text }) },
    { label: "Save as Markdown", icon: <Icons.doc />, onSelect: () => send("save", { text: msg.text, persona }) },
    "separator" as const,
    { label: "Delete", icon: <Icons.trash />, destructive: true, onSelect: () => ref.current && onDelete(ref.current) },
  ];

  return (
    <motion.div
      layout="position"
      ref={ref}
      data-id={msg.id}
      className={`msg ${mine ? "msg-user" : "msg-assistant"}`}
      data-flash={flashing || undefined}
      initial={{ opacity: 0, y: 14, scale: 0.98 }}
      animate={{ opacity: 1, y: 0, scale: 1 }}
      transition={{ type: "spring", stiffness: 380, damping: 32 }}
    >
      <ContextMenu aria-label="Message" items={items} className={mine ? "bubble-wrap" : "card-wrap"}>
        <Glass className={mine ? "bubble" : "card"} tint={mine ? (persona === "rex" ? "#ff7a2e" : "#3d86ff") : undefined}>
          {msg.pending && (
            <div className="agent-status" role="status">
              <span className="agent-ring" aria-hidden="true" />
              <span>Working in your apps</span>
              <Elapsed since={msg.date} />
            </div>
          )}
          {(msg.text || !msg.pending) && (
            <div className="prose">
              <Markdown text={msg.text} highlight={highlight} />
              {live && <span className="caret" aria-hidden="true" />}
            </div>
          )}
        </Glass>
      </ContextMenu>
      {!mine && !live && !msg.pending && msg.text && (
        <div className="msg-actions">
          <LiquidCopy onCopy={copy} />
          <ShareBloom
            actions={[
              { label: "Read aloud", icon: <Icons.speak />, onSelect: () => send("speak", { text: msg.text }) },
              { label: "Save as Markdown", icon: <Icons.doc />, onSelect: () => send("save", { text: msg.text, persona }) },
              { label: "Share", icon: <Icons.share />, onSelect: (r) => send("share", { text: msg.text, rect: anchor(r) }) },
            ]}
          />
          {source(msg) && <span className="msg-source">{source(msg)}</span>}
        </div>
      )}
    </motion.div>
  );
}

const suggestions: Record<Persona, string[]> = {
  rex: ["Open Calculator", "Draft a polite follow-up email", "Explain this error in plain words", "Play my music"],
  atlas: ["What's on my screen?", "Summarise this page", "Read the error in this window"],
};

export const Transcript = forwardRef<
  TranscriptHandle,
  { persona: Persona; messages: Msg[]; thinking: boolean; streaming: boolean; highlight: string; onScrolledAway: (away: boolean) => void; scroller: HTMLDivElement | null }
>(function Transcript({ persona, messages, thinking, streaming, highlight, onScrolledAway, scroller }, ref) {
  const [flash, setFlash] = useState<string | null>(null);
  const [hidden, setHidden] = useState<Set<string>>(new Set());
  const stick = useRef(true);
  const prevCount = useRef(messages.length);

  useImperativeHandle(ref, () => ({
    jumpTo: (id) => {
      requestAnimationFrame(() => {
        const el = scroller?.querySelector<HTMLElement>(`[data-id="${id}"]`);
        if (!el || !scroller) return;
        const top = el.offsetTop - scroller.clientHeight / 2 + el.offsetHeight / 2;
        scroller.scrollTo({ top, behavior: "smooth" });
        setFlash(id);
        setTimeout(() => setFlash(null), 1600);
      });
    },
    scrollToEnd: () => scroller?.scrollTo({ top: scroller.scrollHeight, behavior: "smooth" }),
  }));

  useEffect(() => {
    if (!scroller) return;
    let frame = 0;
    const fadeEdges = () => {
      frame = 0;
      const top = (document.querySelector(".head")?.getBoundingClientRect().bottom ?? 0) + 24;
      const bottom = document.querySelector(".composer")?.getBoundingClientRect().top ?? innerHeight;
      scroller.querySelectorAll<HTMLElement>(".msg > *").forEach((el) => {
        const r = el.getBoundingClientRect();
        const reach = Math.min(r.height, 44);
        const o = Math.max(0, Math.min(1, (r.bottom - top) / reach, (bottom - r.top) / reach));
        const v = o >= 1 ? "" : o.toFixed(2);
        if (el.style.opacity !== v) el.style.opacity = v;
      });
    };
    const queue = () => {
      if (!frame) frame = requestAnimationFrame(fadeEdges);
    };
    const onScroll = () => {
      const away = scroller.scrollHeight - scroller.scrollTop - scroller.clientHeight > 80;
      stick.current = !away;
      onScrolledAway(away);
      queue();
    };
    scroller.addEventListener("scroll", onScroll, { passive: true });
    const ro = new ResizeObserver(queue);
    ro.observe(scroller);
    if (scroller.firstElementChild) ro.observe(scroller.firstElementChild);
    queue();
    return () => {
      scroller.removeEventListener("scroll", onScroll);
      ro.disconnect();
      cancelAnimationFrame(frame);
    };
  }, [scroller, onScrolledAway]);

  const last = messages[messages.length - 1];
  useEffect(() => {
    if (!scroller) return;
    const grew = messages.length > prevCount.current;
    prevCount.current = messages.length;
    if (stick.current || (grew && last?.role === "user")) {
      scroller.scrollTo({ top: scroller.scrollHeight, behavior: grew ? "smooth" : "auto" });
    }
  }, [messages.length, last?.text, thinking, scroller, last?.role]);

  useEffect(() => {
    stick.current = true;
    requestAnimationFrame(() => scroller?.scrollTo({ top: scroller.scrollHeight }));
  }, [persona, scroller]);

  const remove = async (id: string, el: HTMLElement) => {
    await dissolve([el]);
    setHidden((h) => new Set(h).add(id));
    send("delete", { id, persona });
  };

  const visible = messages.filter((m) => !hidden.has(m.id));
  const name = persona === "rex" ? "Rex" : "Atlas";

  if (!visible.length && !thinking) {
    return (
      <motion.div key={persona} className="empty" initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ duration: 0.2 }}>
        <p className="empty-kicker">{persona === "rex" ? "Rex" : "Atlas"}</p>
        <p className="empty-title">{persona === "rex" ? "Ask, or tell it what to do." : "Ask about what's on screen."}</p>
        <p className="empty-sub">
          {persona === "rex" ? "Answers come from Ollama. Tasks in your apps go to OpenClaw. All of it runs on this Mac." : "Atlas looks only when you send, and nothing leaves this Mac."}
        </p>
        <Glass className="empty-list">
          {suggestions[persona].map((s) => (
            <button key={s} type="button" className="empty-row" onClick={() => send("send", { text: s })}>
              <span>{s}</span>
              <Icons.chevron />
            </button>
          ))}
        </Glass>
      </motion.div>
    );
  }

  return (
    <div className="transcript" data-glisse-refraction="off">
      <AnimatePresence initial={false}>
        {visible.map((m, i) => (
          <Message
            key={m.id}
            msg={m}
            persona={persona}
            live={streaming && i === visible.length - 1 && m.role === "assistant"}
            highlight={highlight}
            flashing={flash === m.id}
            onDelete={(el) => remove(m.id, el)}
          />
        ))}
        {thinking && <Thinking key="thinking" label={name} />}
      </AnimatePresence>
    </div>
  );
});
