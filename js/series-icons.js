// A small picture beside the name of a series in the set row and under All sets (Marko 2026-12-27, mockup
// series-icons, variant B). A series without one here shows only its name.
const HAT = '<path d="M5.6 13.2C5.6 7.4 8 4.4 12 4.4s6.4 3 6.4 8.8z" fill="#f4c84a"/><path d="M5.5 11h13l.2 3.6H5.3z" fill="#e3120b"/><path d="M12 13.4c6.4 0 11 1.6 11 3.6s-4.6 3.4-11 3.4S1 19 1 17s4.6-3.6 11-3.6z" fill="#f4c84a"/>';
const STAR = `<path d="M${Array.from({ length: 10 }, (_, i) => {
  const r = i % 2 ? 4.5 : 11;
  const t = Math.PI * (i / 5 - 0.5);
  return `${(12 + r * Math.cos(t)).toFixed(2)} ${(12.8 + r * Math.sin(t)).toFixed(2)}`;
}).join('L')}z" fill="#b45cf0" stroke="#b45cf0" stroke-linejoin="round"/>`;
const SLIME = '<path d="M12 1.6c.5 3.4 2.2 5 4.8 7 3.6 2.7 6.2 5 6.2 8.2 0 3.8-4.6 5.6-11 5.6S1 20.6 1 16.8c0-3.2 2.6-5.5 6.2-8.2 2.6-2 4.3-3.6 4.8-7z" fill="#3aa0ff"/><g fill="#fff"><circle cx="8.3" cy="14" r="2.1"/><circle cx="15.7" cy="14" r="2.1"/></g><g fill="#0b1a2c"><circle cx="8.3" cy="14" r="1"/><circle cx="15.7" cy="14" r="1"/></g><path d="M7.2 17.6c1.3 1.5 2.9 2.1 4.8 2.1s3.5-.6 4.8-2.1" fill="none" stroke="#d3222a" stroke-width="1.5" stroke-linecap="round"/>';

const ICONS = { onepiece: HAT, jojo: STAR, dragonquest: SLIME };

// The drawing for a series' name as SVG text, or null.
export function seriesIcon(name) {
  const key = Object.hasOwn(ICONS, norm(name)) ? norm(name) : null;
  return key && `<svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true">${ICONS[key]}</svg>`;
}
const norm = name => String(name ?? '').toLowerCase().replace(/[^a-z0-9]/g, '');
