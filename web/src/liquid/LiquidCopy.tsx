import { Button } from "glisse";
import { AnimatePresence, motion } from "motion/react";
import { useEffect, useRef, useState } from "react";

function CopyGlyph({ done }: { done: boolean }) {
  const spring = { type: "spring", stiffness: 520, damping: 30 } as const;
  const sheet = (x: number, delay = 0) => (
    <motion.rect
      fill="none"
      stroke="currentColor"
      strokeWidth="1.6"
      initial={false}
      animate={done ? { x: 4.5, y: 4.5, width: 9, height: 9, rx: 4.5, opacity: 0 } : { x, y: x, width: 8, height: 8, rx: 2, opacity: 1 }}
      transition={{ ...spring, delay }}
    />
  );
  return (
    <svg viewBox="0 0 18 18" aria-hidden="true" style={{ overflow: "visible" }}>
      {sheet(6.5)}
      {sheet(3.5, 0.03)}
      <motion.path
        d="M5.4 9.3l2.4 2.4 4.8-5"
        fill="none"
        stroke="currentColor"
        strokeWidth="1.9"
        strokeLinecap="round"
        strokeLinejoin="round"
        initial={false}
        animate={done ? { pathLength: 1, opacity: 1 } : { pathLength: 0, opacity: 0 }}
        transition={done ? { duration: 0.32, delay: 0.12, ease: [0.65, 0, 0.35, 1] } : { duration: 0.1 }}
      />
    </svg>
  );
}

export function LiquidCopy({ onCopy }: { onCopy: () => void }) {
  const [done, setDone] = useState(false);
  const timer = useRef(0);
  useEffect(() => () => clearTimeout(timer.current), []);

  const press = () => {
    onCopy();
    setDone(true);
    clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setDone(false), 1600);
  };

  return (
    <Button size="sm" icon={<CopyGlyph done={done} />} tint={done ? "#5ee6a0" : undefined} onClick={press} aria-label={done ? "Copied" : "Copy"}>
      <span className="roll">
        <span className="roll-sizer" aria-hidden="true">
          Copied
        </span>
        <AnimatePresence initial={false} mode="popLayout">
          <motion.span
            key={done ? "copied" : "copy"}
            className="roll-text"
            initial={{ y: done ? 12 : -12, opacity: 0, filter: "blur(3px)" }}
            animate={{ y: 0, opacity: 1, filter: "blur(0px)" }}
            exit={{ y: done ? -12 : 12, opacity: 0, filter: "blur(3px)" }}
            transition={{ duration: done ? 0.16 : 0.1, ease: "easeOut" }}
          >
            {done ? "Copied" : "Copy"}
          </motion.span>
        </AnimatePresence>
      </span>
    </Button>
  );
}
