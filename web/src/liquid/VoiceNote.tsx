import { motion, useMotionValue, useTransform } from "motion/react";
import { useEffect, useRef, useState } from "react";
import { useLevel } from "../bridge";
import { Icons } from "../icons";

const BARS = 28;

export function Waveform({ active }: { active: boolean }) {
  const level = useLevel();
  const history = useRef<number[]>(Array(BARS).fill(0));
  const [, force] = useState(0);
  const last = useRef(0);

  useEffect(() => {
    if (!active) return;
    const now = performance.now();
    if (now - last.current < 55) return;
    last.current = now;
    history.current = [...history.current.slice(1), level];
    force((n) => n + 1);
  }, [level, active]);

  useEffect(() => {
    if (!active) history.current = Array(BARS).fill(0);
  }, [active]);

  return (
    <div className="wave" aria-hidden="true">
      {history.current.map((v, i) => (
        <motion.span
          key={i}
          className="wave-bar"
          animate={{ scaleY: 0.12 + Math.min(1, v * 1.6) * 0.88 }}
          transition={{ type: "spring", stiffness: 600, damping: 28 }}
        />
      ))}
    </div>
  );
}

export function useVoiceNote(opts: { start: () => void; stop: () => void; cancel: () => void }) {
  const [mode, setMode] = useState<"idle" | "hold" | "locked">("idle");
  const dragX = useMotionValue(0);
  const pressAt = useRef(0);
  const originX = useRef(0);
  const cancelled = useRef(false);
  const binHot = useTransform(dragX, (x) => x < -90);
  const [hot, setHot] = useState(false);
  useEffect(() => binHot.on("change", setHot), [binHot]);

  const onPointerDown = (e: React.PointerEvent) => {
    e.currentTarget.setPointerCapture(e.pointerId);
    pressAt.current = performance.now();
    originX.current = e.clientX;
    cancelled.current = false;
    if (mode === "locked") return;
    dragX.set(0);
    setMode("hold");
    opts.start();
  };

  const onPointerMove = (e: React.PointerEvent) => {
    if (mode !== "hold") return;
    dragX.set(Math.min(0, e.clientX - originX.current));
  };

  const onPointerUp = () => {
    const quick = performance.now() - pressAt.current < 260;
    if (mode === "locked") {
      setMode("idle");
      opts.stop();
      return;
    }
    if (mode !== "hold") return;
    if (dragX.get() < -90) {
      cancelled.current = true;
      setMode("idle");
      opts.cancel();
    } else if (quick) {
      setMode("locked");
    } else {
      setMode("idle");
      opts.stop();
    }
    dragX.set(0);
  };

  const cancel = () => {
    setMode("idle");
    dragX.set(0);
    opts.cancel();
  };

  return { mode, dragX, hot, onPointerDown, onPointerMove, onPointerUp, cancel };
}

export function RecordingBar({
  transcript,
  mode,
  dragX,
  hot,
  onCancel,
}: {
  transcript: string;
  mode: "hold" | "locked";
  dragX: ReturnType<typeof useMotionValue<number>>;
  hot: boolean;
  onCancel: () => void;
}) {
  const [seconds, setSeconds] = useState(0);
  useEffect(() => {
    const t0 = Date.now();
    const id = setInterval(() => setSeconds(Math.floor((Date.now() - t0) / 1000)), 250);
    return () => clearInterval(id);
  }, []);
  const time = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
  const squeeze = useTransform(dragX, [-160, 0], [0.86, 1]);

  return (
    <motion.div className="rec" style={{ scaleX: squeeze, originX: 1 }}>
      <motion.button
        type="button"
        className="rec-bin"
        data-hot={hot || undefined}
        aria-label="Discard recording"
        onClick={onCancel}
        animate={{ scale: hot ? 1.25 : 1, rotate: hot ? -12 : 0 }}
        transition={{ type: "spring", stiffness: 500, damping: 18 }}
      >
        <Icons.trash />
      </motion.button>
      <span className="rec-dot" />
      <span className="rec-time">{time}</span>
      <div className="rec-body">
        <Waveform active />
        <span className="rec-words">{transcript || (mode === "locked" ? "Listening. Tap the mic to send." : "Listening. Slide left to cancel.")}</span>
      </div>
    </motion.div>
  );
}
