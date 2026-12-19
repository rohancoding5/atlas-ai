import { animate, motion, useMotionValue, useSpring, useTransform } from "motion/react";
import { useEffect, useRef, useState, type ReactNode } from "react";

export function ElasticSlider({
  value,
  onChange,
  min = 0,
  max = 1,
  step = 0.01,
  marks = [],
  format = (v) => `${Math.round(v * 100)}%`,
  startIcon,
  endIcon,
  label,
}: {
  value: number;
  onChange: (v: number) => void;
  min?: number;
  max?: number;
  step?: number;
  marks?: number[];
  format?: (v: number) => string;
  startIcon?: ReactNode;
  endIcon?: ReactNode;
  label: string;
}) {
  const track = useRef<HTMLDivElement>(null);
  const [held, setHeld] = useState(false);
  const overflow = useMotionValue(0);
  const velocity = useMotionValue(0);
  const tilt = useSpring(useTransform(velocity, [-2, 2], [-14, 14]), { stiffness: 300, damping: 20 });
  const fraction = (value - min) / (max - min);
  const lastX = useRef(0);
  const lastT = useRef(0);

  const stretchX = useTransform(overflow, (o) => 1 + Math.abs(o) / 260);
  const originX = useTransform(overflow, (o) => (o < 0 ? 1 : 0));
  const shiftStart = useTransform(overflow, (o) => (o < 0 ? o * 0.6 : 0));
  const shiftEnd = useTransform(overflow, (o) => (o > 0 ? o * 0.6 : 0));
  const heightY = useTransform(overflow, (o) => 1 - Math.min(Math.abs(o) / 200, 0.25));

  useEffect(() => {
    if (!held) animate(velocity, 0, { duration: 0.3 });
  }, [held, velocity]);

  const setFrom = (clientX: number) => {
    const r = track.current!.getBoundingClientRect();
    const raw = (clientX - r.left) / r.width;
    const past = clientX < r.left ? clientX - r.left : clientX > r.right ? clientX - r.right : 0;
    overflow.set(past === 0 ? 0 : Math.sign(past) * 36 * Math.log1p(Math.abs(past) / 36));
    let v = min + Math.min(1, Math.max(0, raw)) * (max - min);
    for (const m of marks) {
      const px = ((m - v) / (max - min)) * r.width;
      if (Math.abs(px) < 7) v = m;
    }
    v = Math.round(v / step) * step;
    if (Math.abs(v - value) > step / 2) onChange(Math.min(max, Math.max(min, v)));
  };

  return (
    <div className="elastic" data-held={held || undefined}>
      <motion.span className="elastic-end" style={{ x: shiftStart }} aria-hidden="true">
        {startIcon}
      </motion.span>
      <motion.div
        ref={track}
        className="elastic-track"
        role="slider"
        tabIndex={0}
        aria-label={label}
        aria-valuemin={min}
        aria-valuemax={max}
        aria-valuenow={value}
        aria-valuetext={format(value)}
        style={{ scaleX: stretchX, scaleY: heightY, originX }}
        onPointerDown={(e) => {
          e.currentTarget.setPointerCapture(e.pointerId);
          setHeld(true);
          lastX.current = e.clientX;
          lastT.current = performance.now();
          setFrom(e.clientX);
        }}
        onPointerMove={(e) => {
          if (!held) return;
          const t = performance.now();
          velocity.set((e.clientX - lastX.current) / Math.max(1, t - lastT.current));
          lastX.current = e.clientX;
          lastT.current = t;
          setFrom(e.clientX);
        }}
        onPointerUp={() => {
          setHeld(false);
          animate(overflow, 0, { type: "spring", stiffness: 520, damping: 14, velocity: velocity.get() * 400 });
        }}
        onPointerCancel={() => {
          setHeld(false);
          animate(overflow, 0, { type: "spring", stiffness: 520, damping: 14 });
        }}
        onKeyDown={(e) => {
          const d = e.key === "ArrowRight" || e.key === "ArrowUp" ? 1 : e.key === "ArrowLeft" || e.key === "ArrowDown" ? -1 : 0;
          if (!d) return;
          e.preventDefault();
          const next = Math.min(max, Math.max(min, value + d * step * 5));
          if (next === value) {
            overflow.set(d * 10);
            animate(overflow, 0, { type: "spring", stiffness: 600, damping: 12 });
          } else onChange(next);
        }}
      >
        <div className="elastic-fill" style={{ width: `${fraction * 100}%` }} />
        {marks.map((m) => (
          <span key={m} className="elastic-mark" style={{ left: `${((m - min) / (max - min)) * 100}%` }} />
        ))}
        <motion.span
          className="elastic-thumb"
          style={{ left: `${fraction * 100}%` }}
          animate={{ scale: held ? 1.28 : 1 }}
          transition={{ type: "spring", stiffness: 500, damping: 24 }}
        />
        <motion.span
          className="elastic-tag"
          style={{ left: `${fraction * 100}%`, rotate: tilt }}
          animate={{ opacity: held ? 1 : 0, y: held ? 0 : 6, scale: held ? 1 : 0.8 }}
          transition={{ type: "spring", stiffness: 500, damping: 30 }}
        >
          {format(value)}
        </motion.span>
      </motion.div>
      <motion.span className="elastic-end" style={{ x: shiftEnd }} aria-hidden="true">
        {endIcon}
      </motion.span>
    </div>
  );
}
