import { isNative, mockReceive, mockState, type AtlasState, type Msg, type Persona } from "./bridge";

export function installMockIfNeeded() {
  if (isNative()) return;
  const id = () => Math.random().toString(36).slice(2);
  const now = Date.now();
  const demo: Msg[] = [
    { id: id(), role: "user", text: "Plan a 10 day trip to Japan. First time, Tokyo and Kyoto for sure.", date: now - 600000 },
    {
      id: id(),
      role: "assistant",
      text:
        "Here is a clean shape for it:\n\n**Days 1 to 5, Tokyo.** Shibuya and Shinjuku for the energy, Asakusa and Ueno for the older city, and a day trip to Nikko or Kamakura.\n\n**Days 6 to 9, Kyoto.** Fushimi Inari early, Arashiyama in the afternoon, Gion in the evening. Add a half day in Nara.\n\n**Day 10,** back to Tokyo for the flight out.\n\nBook the `Shinkansen` a few weeks ahead. Want a day by day version?",
      date: now - 590000,
    },
    { id: id(), role: "user", text: "Yes, but keep it light. I hate rushing.", date: now - 300000 },
    { id: id(), role: "assistant", text: "Understood. Two real activities a day, everything else is wandering, food, and rest.", date: now - 290000 },
  ];
  let s: AtlasState = {
    ...mockState(),
    expanded: !location.hash.includes("collapsed"),
    messages: { rex: demo, atlas: [] },
    neural: true,
    setup: {
      ollama: "running",
      text: { name: "llama3.2:3b", size: "2 GB", installed: true, progress: null, status: null },
      vision: { name: "moondream", size: "1.7 GB", installed: false, progress: null, status: null },
      voice: "granted",
      screen: "notDetermined",
      error: null,
    },
    settings: {
      voice: "am_michael",
      voices: ["am_adam", "am_echo", "am_eric", "am_fenrir", "am_liam", "am_michael", "am_onyx", "am_puck"],
      shell: true,
      wakeTimeout: 7,
      volume: 0.8,
    },
    wakeActive: true,
    voice: { state: location.hash.includes("voice") ? "speaking" : "idle", label: "Jarvis" },
    tasks: [
      { id: id(), text: "Book the Shinkansen", done: false },
      { id: id(), text: "Renew passport", done: true },
    ],
  };
  const push = () => mockReceive({ type: "state", state: s });
  const set = (patch: Partial<AtlasState>) => ((s = { ...s, ...patch }), push());
  const setMessages = (p: Persona, list: Msg[]) => set({ messages: { ...s.messages, [p]: list } });
  let levelTimer = 0;

  const reply = (p: Persona, prompt: string) => {
    set({ thinking: true });
    const answer =
      p === "atlas"
        ? "I can see a code editor with a **Swift** file open and a terminal below it. The build output ends with `Done`."
        : `Here is a short take on "${prompt.slice(0, 40)}":\n\n- Start with the smallest version that works.\n- Measure before you optimise.\n- Keep the loop tight.\n\nWant me to go deeper on any of these?`;
    setTimeout(() => {
      const msg: Msg = { id: id(), role: "assistant", text: "", date: Date.now() };
      setMessages(p, [...s.messages[p], msg]);
      set({ thinking: false, streaming: true });
      let i = 0;
      const t = setInterval(() => {
        i += 3;
        const list = s.messages[p].map((m) => (m.id === msg.id ? { ...m, text: answer.slice(0, i) } : m));
        setMessages(p, list);
        if (i >= answer.length) {
          clearInterval(t);
          set({ streaming: false });
        }
      }, 24);
    }, 900);
  };

  window.__atlasMock = (m) => {
    switch (m.type) {
      case "ready":
        push();
        break;
      case "send": {
        const text = String(m.text);
        setMessages(s.persona, [...s.messages[s.persona], { id: id(), role: "user", text, date: Date.now() }]);
        reply(s.persona, text);
        break;
      }
      case "persona":
        set({ persona: m.persona as Persona });
        break;
      case "clear":
        setMessages(s.persona, []);
        break;
      case "delete":
        setMessages(m.persona as Persona, s.messages[m.persona as Persona].filter((x) => x.id !== m.id));
        break;
      case "stop":
        set({ thinking: false, streaming: false, speaking: false });
        break;
      case "attachScreen":
        set({ attachScreen: Boolean(m.on) });
        break;
      case "voiceStart":
        set({ listening: true, transcript: "" });
        levelTimer = window.setInterval(() => {
          mockReceive({ type: "level", value: Math.min(1, Math.abs(Math.sin(Date.now() / 180)) * 0.7 + Math.random() * 0.3) });
          const words = "what is the weather like in Kyoto this weekend".split(" ");
          const n = Math.min(words.length, Math.floor((Date.now() % 100000) / 400) % (words.length + 1));
          set({ transcript: words.slice(0, n).join(" ") });
        }, 60);
        break;
      case "voiceStop":
      case "voiceCancel": {
        clearInterval(levelTimer);
        const text = s.transcript || "What is the weather like in Kyoto this weekend";
        set({ listening: false, transcript: "" });
        if (m.type === "voiceStop") {
          setMessages(s.persona, [...s.messages[s.persona], { id: id(), role: "user", text, date: Date.now() }]);
          reply(s.persona, text);
        }
        break;
      }
      case "setting":
        set({ settings: { ...s.settings, [String(m.key)]: m.value } });
        break;
      case "pull": {
        const key = m.model === "vision" ? "vision" : "text";
        let p = 0;
        const t = setInterval(() => {
          p = Math.min(1, p + 0.05);
          const info = { ...s.setup[key], progress: p < 1 ? p : null, status: p < 1 ? "Downloading" : null, installed: p >= 1 };
          set({ setup: { ...s.setup, [key]: info } });
          if (p >= 1) clearInterval(t);
        }, 150);
        break;
      }
      case "taskAdd":
        set({ tasks: [{ id: id(), text: String(m.text), done: false }, ...s.tasks] });
        break;
      case "taskToggle":
        set({ tasks: s.tasks.map((t) => (t.id === m.id ? { ...t, done: !t.done } : t)) });
        break;
      case "taskRemove":
        set({ tasks: s.tasks.filter((t) => t.id !== m.id) });
        break;
      case "copy":
        navigator.clipboard?.writeText(String(m.text)).catch(() => {});
        break;
      default:
        console.log("[mock]", m);
    }
  };
}
