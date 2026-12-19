import { Button, Glass, SearchField } from "glisse";
import { AnimatePresence, motion, useMotionValue, useSpring } from "motion/react";
import { useEffect, useMemo, useRef } from "react";
import type { Msg, Persona } from "../bridge";
import { Icons } from "../icons";
import { plain } from "../markdown";

export interface Hit {
  persona: Persona;
  msg: Msg;
  snippet: [string, string, string];
}

export function findHits(messages: Record<Persona, Msg[]>, query: string): Hit[] {
  const q = query.trim().toLowerCase();
  if (q.length < 2) return [];
  const hits: Hit[] = [];
  (["rex", "atlas"] as Persona[]).forEach((persona) => {
    for (const msg of messages[persona]) {
      const text = plain(msg.text);
      const at = text.toLowerCase().indexOf(q);
      if (at === -1) continue;
      const from = Math.max(0, at - 28);
      const to = Math.min(text.length, at + q.length + 48);
      hits.push({
        persona,
        msg,
        snippet: [(from > 0 ? "..." : "") + text.slice(from, at), text.slice(at, at + q.length), text.slice(at + q.length, to) + (to < text.length ? "..." : "")],
      });
    }
  });
  return hits.reverse().slice(0, 30);
}

export function LiveSearch({
  open,
  onOpenChange,
  query,
  onQueryChange,
  messages,
  onPick,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  query: string;
  onQueryChange: (q: string) => void;
  messages: Record<Persona, Msg[]>;
  onPick: (hit: Hit) => void;
}) {
  const field = useRef<HTMLDivElement>(null);
  const lean = useMotionValue(0);
  const leanX = useSpring(lean, { stiffness: 250, damping: 20 });
  const hits = useMemo(() => findHits(messages, query), [messages, query]);

  useEffect(() => {
    if (open) setTimeout(() => field.current?.querySelector("input")?.focus(), 60);
  }, [open]);

  return (
    <div className="search-wrap">
      <motion.div
        ref={field}
        className="search-morph"
        animate={{ width: open ? 238 : 32 }}
        transition={{ type: "spring", stiffness: 380, damping: open ? 24 : 34 }}
        style={{ x: leanX }}
        onPointerMove={(e) => {
          if (!open) return;
          const r = e.currentTarget.getBoundingClientRect();
          lean.set(((e.clientX - (r.left + r.width / 2)) / r.width) * 6);
        }}
        onPointerLeave={() => lean.set(0)}
      >
        <AnimatePresence initial={false} mode="popLayout">
          {open ? (
            <motion.div
              key="field"
              className="search-field"
              initial={{ opacity: 0, filter: "blur(4px)" }}
              animate={{ opacity: 1, filter: "blur(0px)" }}
              exit={{ opacity: 0, filter: "blur(4px)" }}
              transition={{ duration: 0.16 }}
            >
              <SearchField
                aria-label="Search both conversations"
                placeholder="Search Rex and Atlas"
                size="sm"
                value={query}
                onValueChange={onQueryChange}
                onKeyDown={(e) => {
                  if (e.key === "Escape") onOpenChange(false);
                  if (e.key === "Enter" && hits[0]) onPick(hits[0]);
                }}
                onBlur={() => !query && onOpenChange(false)}
              />
            </motion.div>
          ) : (
            <motion.div key="icon" initial={{ opacity: 0, scale: 0.6 }} animate={{ opacity: 1, scale: 1 }} exit={{ opacity: 0, scale: 0.6 }} transition={{ duration: 0.14 }}>
              <Button size="sm" icon={<Icons.search />} aria-label="Search" onClick={() => onOpenChange(true)} />
            </motion.div>
          )}
        </AnimatePresence>
      </motion.div>

      <AnimatePresence>
        {open && query.trim().length >= 2 && (
          <motion.div
            className="search-results-pos"
            initial={{ opacity: 0, y: -8, scale: 0.96, filter: "blur(6px)" }}
            animate={{ opacity: 1, y: 0, scale: 1, filter: "blur(0px)" }}
            exit={{ opacity: 0, y: -6, scale: 0.97, filter: "blur(4px)" }}
            transition={{ type: "spring", stiffness: 420, damping: 30 }}
          >
            <Glass className="search-results" style={{ borderRadius: 20 }}>
              <div className="search-count">
                {hits.length === 0 ? "No matches" : `${hits.length} ${hits.length === 1 ? "match" : "matches"}`}
              </div>
              <AnimatePresence initial={false}>
                {hits.map((h, i) => (
                  <motion.button
                    layout
                    key={h.msg.id}
                    type="button"
                    className="search-hit"
                    initial={{ opacity: 0, y: 6 }}
                    animate={{ opacity: 1, y: 0, transition: { delay: Math.min(i, 8) * 0.025 } }}
                    exit={{ opacity: 0 }}
                    onMouseDown={(e) => e.preventDefault()}
                    onClick={() => onPick(h)}
                  >
                    <span className={`badge badge-${h.persona}`}>{h.persona === "rex" ? "Rex" : "Atlas"}</span>
                    <span className="search-snippet">
                      {h.msg.role === "user" && <span className="search-you">You: </span>}
                      {h.snippet[0]}
                      <mark className="hit">{h.snippet[1]}</mark>
                      {h.snippet[2]}
                    </span>
                  </motion.button>
                ))}
              </AnimatePresence>
            </Glass>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  );
}
