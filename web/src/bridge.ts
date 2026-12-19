import { useSyncExternalStore } from "react";

export type Persona = "rex" | "atlas";
export type Perm = "granted" | "notDetermined" | "denied";
export type EngineState = "checking" | "running" | "notRunning" | "notInstalled";

export interface Msg {
  id: string;
  role: "user" | "assistant";
  text: string;
  date: number;
  via?: "ollama" | "openclaw" | "mac";
  seconds?: number;
  pending?: boolean;
}

export type AgentState = "notInstalled" | "stopped" | "starting" | "ready";

export interface ModelInfo {
  name: string;
  size: string;
  installed: boolean;
  progress: number | null;
  status: string | null;
}

export interface AtlasState {
  expanded: boolean;
  persona: Persona;
  messages: Record<Persona, Msg[]>;
  thinking: boolean;
  streaming: boolean;
  attachScreen: boolean;
  listening: boolean;
  speaking: boolean;
  transcript: string;
  wakeActive: boolean;
  neural: boolean;
  voice: { state: VoiceState; label: string };
  tasks: Task[];
  setup: {
    ollama: EngineState;
    text: ModelInfo;
    vision: ModelInfo;
    agent: ModelInfo;
    visionIsChat: boolean;
    agentIsChat: boolean;
    tier: number;
    openclaw: AgentState;
    onCPU: boolean;
    voice: Perm;
    screen: Perm;
    error: string | null;
  };
  settings: {
    voice: string;
    voices: string[];
    shell: boolean;
    wakeTimeout: number;
    volume: number;
  };
}

export type Overlay = "setup" | "settings" | "tasks" | null;

export type VoiceState = "idle" | "listening" | "thinking" | "speaking";

export interface Task {
  id: string;
  text: string;
  done: boolean;
}

type Incoming =
  | { type: "state"; state: AtlasState }
  | { type: "level"; value: number }
  | { type: "open"; what: Overlay }
  | { type: "focus" };

const empty: AtlasState = {
  expanded: false,
  persona: "rex",
  messages: { rex: [], atlas: [] },
  thinking: false,
  streaming: false,
  attachScreen: true,
  listening: false,
  speaking: false,
  transcript: "",
  wakeActive: false,
  neural: false,
  voice: { state: "idle", label: "" },
  tasks: [],
  setup: {
    ollama: "checking",
    text: { name: "llama3.2:3b", size: "2 GB", installed: false, progress: null, status: null },
    vision: { name: "moondream", size: "1.7 GB", installed: false, progress: null, status: null },
    agent: { name: "llama3.2:3b", size: "2 GB", installed: false, progress: null, status: null },
    visionIsChat: false,
    agentIsChat: true,
    tier: 8,
    openclaw: "notInstalled",
    onCPU: false,
    voice: "notDetermined",
    screen: "notDetermined",
    error: null,
  },
  settings: { voice: "am_michael", voices: [], shell: true, wakeTimeout: 7, volume: 1 },
};

let state: AtlasState = empty;

let overlay: Overlay = null;
let level = 0;
const stateListeners = new Set<() => void>();
const overlayListeners = new Set<() => void>();
const levelListeners = new Set<() => void>();
const focusListeners = new Set<() => void>();

const emit = (set: Set<() => void>) => set.forEach((fn) => fn());

function receive(message: Incoming) {
  switch (message.type) {
    case "state":
      state = message.state;
      emit(stateListeners);
      break;
    case "level":
      level = message.value;
      emit(levelListeners);
      break;
    case "open":
      setOverlay(message.what);
      break;
    case "focus":
      emit(focusListeners);
      break;
  }
}

declare global {
  interface Window {
    __atlas: { receive: (m: Incoming) => void };
    webkit?: { messageHandlers?: { atlas?: { postMessage: (m: unknown) => void } } };
    __atlasMock?: (m: { type: string; [k: string]: unknown }) => void;
  }
}

window.__atlas = { receive };

export const isNative = () => Boolean(window.webkit?.messageHandlers?.atlas);

export function send(type: string, payload: Record<string, unknown> = {}) {
  const message = { type, ...payload };
  if (window.webkit?.messageHandlers?.atlas) window.webkit.messageHandlers.atlas.postMessage(message);
  else window.__atlasMock?.(message);
}

export function setOverlay(next: Overlay) {
  if (overlay === next) return;
  overlay = next;
  emit(overlayListeners);
  send("hold", { key: "overlay", on: next != null });
}

export function useAtlas(): AtlasState {
  return useSyncExternalStore(
    (fn) => (stateListeners.add(fn), () => stateListeners.delete(fn)),
    () => state,
  );
}

export function useOverlay(): Overlay {
  return useSyncExternalStore(
    (fn) => (overlayListeners.add(fn), () => overlayListeners.delete(fn)),
    () => overlay,
  );
}

export function useLevel(): number {
  return useSyncExternalStore(
    (fn) => (levelListeners.add(fn), () => levelListeners.delete(fn)),
    () => level,
  );
}

export function onFocusRequest(fn: () => void) {
  focusListeners.add(fn);
  return () => {
    focusListeners.delete(fn);
  };
}

export const mockReceive = receive;
export const mockState = () => state;
