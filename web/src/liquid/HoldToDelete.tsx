import { animate, motion, useMotionValue, useTransform } from "motion/react";
import { useEffect, useRef, useState } from "react";
import { Icons } from "../icons";

export function HoldToDelete({
  label = "Hold to clear",
  doneLabel = "Cleared",
  duration = 1200,
  onConfirm,
  disabled,
}: {
  label?: string;
  doneLabel?: string;
  duration?: number;
  onConfirm: () => void;
  disabled?: boolean;
}) {
  const progress = useMotionValue(0);
  const [holding, setHolding] = useState(false);
  const [done, setDone] = useState(false);
  const [shaking, setShaking] = useState(false);
  const raf = useRef(0);
  const origin = useRef<{ x: number; y: number } | null>(null);
  const clip = useTransform(progress, (p) => `inset(0 ${100 - p * 100}% 0 0 round 999px)`);
  const fillWidth = useTransform(progress, (p) => `${p * 100}%`);

  useEffect(() => () => cancelAnimationFrame(raf.current), []);
  useEffect(() => progress.on("change", (p) => setShaking(p > 0.75 && p < 1)), [progress]);

  const start = (e: React.PointerEvent) => {
    if (disabled || done) return;
    (e.target as Element).setPointerCapture?.(e.pointerId);
    origin.current = { x: e.clientX, y: e.clientY };
    setHolding(true);
    progress.stop();
    let last = performance.now();
    const tick = (t: number) => {
      const next = Math.min(1, progress.get() + (t - last) / duration);
      last = t;
      progress.set(next);
      if (next >= 1) return commit();
      raf.current = requestAnimationFrame(tick);
    };
    raf.current = requestAnimationFrame(tick);
  };

  const release = () => {
    cancelAnimationFrame(raf.current);
    setHolding(false);
    origin.current = null;
    if (progress.get() < 1) animate(progress, 0, { type: "spring", stiffness: 260, damping: 26 });
  };

  const move = (e: React.PointerEvent) => {
    if (!origin.current) return;
    const el = e.currentTarget.getBoundingClientRect();
    const outside = e.clientX < el.left - 24 || e.clientX > el.right + 24 || e.clientY < el.top - 24 || e.clientY > el.bottom + 24;
    if (outside) release();
  };

  const commit = () => {
    cancelAnimationFrame(raf.current);
    setHolding(false);
    setDone(true);
    onConfirm();
    setTimeout(() => {
      setDone(false);
      progress.set(0);
    }, 1400);
  };

  return (
    <motion.button
      type="button"
      className="hold"
      data-done={done || undefined}
      aria-label={`${label}. Press and hold.`}
      disabled={disabled}
      onPointerDown={start}
      onPointerUp={release}
      onPointerCancel={release}
      onPointerMove={move}
      onKeyDown={(e) => {
        if ((e.key === "Enter" || e.key === " ") && !e.repeat && !holding) start(e as unknown as React.PointerEvent);
      }}
      onKeyUp={(e) => (e.key === "Enter" || e.key === " ") && release()}
      animate={{ scale: holding ? 0.97 : 1 }}
      transition={{ type: "spring", stiffness: 500, damping: 30 }}
    >
      <motion.span className="hold-fill" style={{ width: fillWidth }} />
      <span className="hold-label">
        <motion.span className="hold-bin" animate={shaking ? { rotate: [0, -12, 10, -8, 6, 0] } : { rotate: 0 }} transition={shaking ? { duration: 0.35, repeat: Infinity } : {}}>
          {done ? <Icons.check /> : <Icons.trash />}
        </motion.span>
        {done ? doneLabel : label}
      </span>
      <motion.span className="hold-label hold-label-on" style={{ clipPath: clip }} aria-hidden="true">
        <span className="hold-bin">{done ? <Icons.check /> : <Icons.trash />}</span>
        {done ? doneLabel : label}
      </motion.span>
    </motion.button>
  );
}
