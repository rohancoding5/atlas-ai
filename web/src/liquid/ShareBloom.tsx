import { Button } from "glisse";
import { AnimatePresence, motion } from "motion/react";
import { useEffect, useRef, useState, type ReactNode } from "react";
import { Icons } from "../icons";

export interface BloomAction {
  label: string;
  icon: ReactNode;
  onSelect: (anchor: DOMRect) => void;
}

export function ShareBloom({ actions }: { actions: BloomAction[] }) {
  const [open, setOpen] = useState(false);
  const root = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const away = (e: PointerEvent) => !root.current?.contains(e.target as Node) && setOpen(false);
    const esc = (e: KeyboardEvent) => e.key === "Escape" && setOpen(false);
    addEventListener("pointerdown", away);
    addEventListener("keydown", esc);
    return () => {
      removeEventListener("pointerdown", away);
      removeEventListener("keydown", esc);
    };
  }, [open]);

  return (
    <div ref={root} className="bloom">
      <Button
        size="sm"
        icon={
          <motion.svg viewBox="0 0 18 18" aria-hidden="true" animate={{ rotate: open ? 90 : 0 }} transition={{ type: "spring", stiffness: 400, damping: 22 }}>
            {open ? <Icons.close /> : <Icons.share />}
          </motion.svg>
        }
        aria-label={open ? "Close share options" : "Share"}
        aria-expanded={open}
        onClick={() => setOpen((v) => !v)}
      />
      <AnimatePresence>
        {open &&
          actions.map((a, i) => (
            <motion.div
              key={a.label}
              className="bloom-bud"
              initial={{ x: -34 * (i + 1), scale: 0.3, opacity: 0, filter: "blur(4px)" }}
              animate={{
                x: 0,
                scale: 1,
                opacity: 1,
                filter: "blur(0px)",
                transition: { type: "spring", stiffness: 430, damping: 18, delay: i * 0.04 },
              }}
              exit={{
                x: -34 * (i + 1),
                scale: 0.3,
                opacity: 0,
                filter: "blur(4px)",
                transition: { type: "spring", stiffness: 520, damping: 46, delay: (actions.length - 1 - i) * 0.03 },
              }}
            >
              <Button
                size="sm"
                icon={a.icon}
                aria-label={a.label}
                title={a.label}
                onClick={(e) => {
                  a.onSelect(e.currentTarget.getBoundingClientRect());
                  setOpen(false);
                }}
              />
            </motion.div>
          ))}
      </AnimatePresence>
    </div>
  );
}
