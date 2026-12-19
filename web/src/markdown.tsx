import { Fragment, type ReactNode } from "react";

export function Markdown({ text, highlight }: { text: string; highlight?: string }) {
  const blocks: ReactNode[] = [];
  const lines = text.split("\n");
  let i = 0;
  let key = 0;
  while (i < lines.length) {
    const line = lines[i];
    if (line.trim().startsWith("```")) {
      const code: string[] = [];
      i++;
      while (i < lines.length && !lines[i].trim().startsWith("```")) code.push(lines[i++]);
      i++;
      blocks.push(
        <pre key={key++} className="md-pre">
          <code>{code.join("\n")}</code>
        </pre>,
      );
      continue;
    }
    if (/^\s*[-*•]\s+/.test(line)) {
      const items: string[] = [];
      while (i < lines.length && /^\s*[-*•]\s+/.test(lines[i])) items.push(lines[i++].replace(/^\s*[-*•]\s+/, ""));
      blocks.push(
        <ul key={key++}>
          {items.map((t, n) => (
            <li key={n}>{inline(t, highlight)}</li>
          ))}
        </ul>,
      );
      continue;
    }
    if (/^\s*\d+[.)]\s+/.test(line)) {
      const items: string[] = [];
      while (i < lines.length && /^\s*\d+[.)]\s+/.test(lines[i])) items.push(lines[i++].replace(/^\s*\d+[.)]\s+/, ""));
      blocks.push(
        <ol key={key++}>
          {items.map((t, n) => (
            <li key={n}>{inline(t, highlight)}</li>
          ))}
        </ol>,
      );
      continue;
    }
    const heading = /^(#{1,4})\s+(.*)$/.exec(line);
    if (heading) {
      blocks.push(
        <p key={key++} className="md-h">
          {inline(heading[2], highlight)}
        </p>,
      );
      i++;
      continue;
    }
    if (!line.trim()) {
      i++;
      continue;
    }
    const para: string[] = [];
    while (i < lines.length && lines[i].trim() && !/^\s*([-*•]|\d+[.)])\s+/.test(lines[i]) && !lines[i].trim().startsWith("```")) {
      para.push(lines[i++]);
    }
    blocks.push(<p key={key++}>{inline(para.join("\n"), highlight)}</p>);
  }
  return <>{blocks}</>;
}

function inline(text: string, highlight?: string): ReactNode {
  const out: ReactNode[] = [];
  const re = /(\*\*[^*]+\*\*|`[^`]+`|\*[^*\s][^*]*\*)/g;
  let last = 0;
  let m: RegExpExecArray | null;
  let k = 0;
  while ((m = re.exec(text))) {
    if (m.index > last) out.push(<Fragment key={k++}>{mark(text.slice(last, m.index), highlight)}</Fragment>);
    const t = m[0];
    if (t.startsWith("**")) out.push(<strong key={k++}>{mark(t.slice(2, -2), highlight)}</strong>);
    else if (t.startsWith("`")) out.push(<code key={k++} className="md-code">{t.slice(1, -1)}</code>);
    else out.push(<em key={k++}>{mark(t.slice(1, -1), highlight)}</em>);
    last = m.index + t.length;
  }
  if (last < text.length) out.push(<Fragment key={k++}>{mark(text.slice(last), highlight)}</Fragment>);
  return out;
}

function mark(text: string, q?: string): ReactNode {
  if (!q || q.length < 2) return text;
  const lower = text.toLowerCase();
  const needle = q.toLowerCase();
  const parts: ReactNode[] = [];
  let from = 0;
  let at = lower.indexOf(needle);
  let k = 0;
  while (at !== -1) {
    if (at > from) parts.push(text.slice(from, at));
    parts.push(
      <mark key={k++} className="hit">
        {text.slice(at, at + needle.length)}
      </mark>,
    );
    from = at + needle.length;
    at = lower.indexOf(needle, from);
  }
  if (from < text.length) parts.push(text.slice(from));
  return parts;
}

export function plain(text: string) {
  return text.replace(/```[\s\S]*?```/g, " ").replace(/[*`#]/g, "").replace(/\s+/g, " ").trim();
}
