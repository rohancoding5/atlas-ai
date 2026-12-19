const icon = (d: string, extra?: React.ReactNode) => (
  <svg viewBox="0 0 18 18" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
    <path d={d} />
    {extra}
  </svg>
);

export const Icons = {
  search: () => icon("M8 3a5 5 0 1 0 0 10A5 5 0 0 0 8 3zM11.6 11.6 15 15"),
  close: () => icon("M4.5 4.5l9 9M13.5 4.5l-9 9"),
  send: () => icon("M9 14.5V3.5M4.5 8 9 3.5 13.5 8"),
  stop: () => (
    <svg viewBox="0 0 18 18" aria-hidden="true">
      <rect x="5" y="5" width="8" height="8" rx="1.8" fill="currentColor" />
    </svg>
  ),
  mic: () => icon("M9 2.5a2.5 2.5 0 0 0-2.5 2.5v4a2.5 2.5 0 0 0 5 0V5A2.5 2.5 0 0 0 9 2.5zM4.5 8.5a4.5 4.5 0 0 0 9 0M9 13v2.5"),
  trash: () => icon("M3.5 5h11M7 5V3.5h4V5M5 5l.6 9.5h6.8L13 5"),
  share: () => icon("M9 11V2.5M6 5.5l3-3 3 3M4.5 8.5v6h9v-6"),
  copy: () => icon("M6.5 6.5h8v8h-8zM11.5 6.5v-3h-8v8h3"),
  doc: () => icon("M5 2.5h5.5L13.5 5.5v10h-8.5zM10.5 2.5v3h3M7.5 9.5h4M7.5 12h4"),
  speak: () => icon("M3 7v4h2.5L9 14V4L5.5 7zM12 6.5a3.5 3.5 0 0 1 0 5M13.8 4.5a6 6 0 0 1 0 9"),
  more: () => (
    <svg viewBox="0 0 18 18" aria-hidden="true" fill="currentColor">
      <circle cx="4.5" cy="9" r="1.3" />
      <circle cx="9" cy="9" r="1.3" />
      <circle cx="13.5" cy="9" r="1.3" />
    </svg>
  ),
  gear: () =>
    icon(
      "M9 6.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5zM9 1.8v1.8M9 14.4v1.8M1.8 9h1.8M14.4 9h1.8M3.9 3.9l1.3 1.3M12.8 12.8l1.3 1.3M3.9 14.1l1.3-1.3M12.8 5.2l1.3-1.3",
    ),
  wrench: () => icon("M11.5 2.8a3.6 3.6 0 0 0-4.3 4.9L2.8 12.1a1.4 1.4 0 0 0 2 2l4.4-4.4a3.6 3.6 0 0 0 4.9-4.3l-2.2 2.2-2-.4-.4-2z"),
  list: () => icon("M6.5 5h8M6.5 9h8M6.5 13h8M3.5 5h.01M3.5 9h.01M3.5 13h.01"),
  wave: () => icon("M2.5 9h1.5M5.5 6v6M8 3.5v11M10.5 6v6M13 7.5v3M15.5 9h.01"),
  eye: () => icon("M1.8 9S4.5 3.8 9 3.8 16.2 9 16.2 9 13.5 14.2 9 14.2 1.8 9 1.8 9zM9 6.8a2.2 2.2 0 1 0 0 4.4 2.2 2.2 0 0 0 0-4.4z"),
  check: () => icon("M3.8 9.5l3.4 3.4 7-7.4"),
  volumeLow: () => icon("M3 7v4h2.5L9 14V4L5.5 7z"),
  volumeHigh: () => icon("M3 7v4h2.5L9 14V4L5.5 7zM12 6.5a3.5 3.5 0 0 1 0 5M13.8 4.5a6 6 0 0 1 0 9"),
  sparkle: () => icon("M9 2c.6 3.6 3.4 6.4 7 7-3.6.6-6.4 3.4-7 7-.6-3.6-3.4-6.4-7-7 3.6-.6 6.4-3.4 7-7z"),
  arrowDown: () => icon("M9 3.5v11M4.5 10 9 14.5 13.5 10"),
  chevron: () => icon("M7 4.5 11.5 9 7 13.5"),
};
