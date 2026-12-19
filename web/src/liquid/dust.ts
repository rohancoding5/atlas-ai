export function dissolve(elements: HTMLElement[], tint = "rgba(235,238,255,") {
  const live = elements.filter((el) => el.isConnected);
  if (!live.length || matchMedia("(prefers-reduced-motion: reduce)").matches) return Promise.resolve();

  const canvas = document.createElement("canvas");
  const dpr = devicePixelRatio || 1;
  canvas.className = "dust";
  canvas.width = innerWidth * dpr;
  canvas.height = innerHeight * dpr;
  document.body.appendChild(canvas);
  const ctx = canvas.getContext("2d")!;
  ctx.scale(dpr, dpr);

  type Grain = { x: number; y: number; vx: number; vy: number; life: number; size: number; delay: number; a: number };
  const grains: Grain[] = [];
  const sweep = 520;
  live.forEach((el, n) => {
    const r = el.getBoundingClientRect();
    const count = Math.min(900, Math.round((r.width * r.height) / 38));
    for (let i = 0; i < count; i++) {
      const fx = Math.random();
      grains.push({
        x: r.left + fx * r.width,
        y: r.top + Math.random() * r.height,
        vx: 0.4 + Math.random() * 1.6,
        vy: -(0.3 + Math.random() * 1.2),
        life: 1,
        size: 0.6 + Math.random() * 1.5,
        delay: fx * sweep + n * 60,
        a: 0.35 + Math.random() * 0.55,
      });
    }
    el.animate(
      [
        { opacity: 1, filter: "blur(0px)", transform: "translateX(0)" },
        { opacity: 0, filter: "blur(6px)", transform: "translateX(18px)" },
      ],
      { duration: sweep + 260, delay: n * 60, easing: "cubic-bezier(.5,0,.75,0)", fill: "forwards" },
    );
  });

  return new Promise<void>((resolve) => {
    setTimeout(resolve, sweep + 300 + (live.length - 1) * 60);
    const t0 = performance.now();
    const frame = (t: number) => {
      const el = t - t0;
      ctx.clearRect(0, 0, innerWidth, innerHeight);
      let alive = 0;
      for (const g of grains) {
        if (el < g.delay) {
          alive++;
          continue;
        }
        g.x += g.vx;
        g.y += g.vy;
        g.vx += 0.02 + Math.random() * 0.03;
        g.vy -= 0.008;
        g.life -= 0.012 + Math.random() * 0.01;
        if (g.life <= 0) continue;
        alive++;
        ctx.fillStyle = `${tint}${(g.a * g.life).toFixed(3)})`;
        ctx.fillRect(g.x, g.y, g.size, g.size);
      }
      if (alive > 0 && el < 3000) requestAnimationFrame(frame);
      else canvas.remove();
    };
    requestAnimationFrame(frame);
  });
}
