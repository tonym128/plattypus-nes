// Shared test harness: boots a ROM in jsnes, reads labels from the .lbl file,
// drives the pads, measures frame cost, and saves PNG screenshots.
import fs from "fs";
import zlib from "zlib";
import { NES, Controller } from "jsnes";
export const B = Controller;

export function boot(rom) {
  const bytes = fs.readFileSync(rom);
  const L = Object.fromEntries(fs.readFileSync(rom.replace(/\.nes$/, ".lbl"), "utf8").trim().split("\n")
    .map(l => { const [, a, n] = l.split(" "); return [n.slice(1), parseInt(a, 16)]; }));
  let last = null;
  const nes = new NES({ onFrame: (fb) => { last = fb; }, onAudioSample: () => {} });
  nes.loadROM(bytes.toString("binary"));
  const m = nes.cpu.mem;
  const cpu = nes.cpu; let total = 0, start = -1, nmiStart = -1, nmiMax = 0;
  const costs = [];
  const orig = cpu.emulate.bind(cpu);
  cpu.emulate = () => {
    const pc = cpu.REG_PC + 1;
    if (pc === L.main_loop) start = total;
    if (pc === L.wait_frame && start >= 0) { costs.push(total - start); start = -1; }
    if (pc === L.nmi) nmiStart = total;
    if (pc === L.nmi_ppu_end && nmiStart >= 0) { nmiMax = Math.max(nmiMax, total - nmiStart); nmiStart = -1; }
    const c = orig(); total += c; return c;
  };
  const held = [new Set(), new Set()];
  const ALL = [B.BUTTON_A, B.BUTTON_B, B.BUTTON_SELECT, B.BUTTON_START, B.BUTTON_UP, B.BUTTON_DOWN, B.BUTTON_LEFT, B.BUTTON_RIGHT];
  const g = {
    nes, m, L, f: 0, costs,
    get: (n, i = 0) => { if (!(n in L)) throw new Error("no label " + n); return m[L[n] + i]; },
    set: (n, v, i = 0) => { m[L[n] + i] = v; },
    s8: (n, i = 0) => { const v = g.get(n, i); return v > 127 ? v - 256 : v; },
    hold(p, btns) {
      for (const b of ALL) {
        if (btns.includes(b) && !held[p].has(b)) { nes.buttonDown(p + 1, b); held[p].add(b); }
        else if (!btns.includes(b) && held[p].has(b)) { nes.buttonUp(p + 1, b); held[p].delete(b); }
      }
    },
    tap(p, b, n = 2) { g.hold(p, [b]); g.step(n); g.hold(p, []); g.step(3); },
    step(n = 1, fn) { for (let i = 0; i < n; i++) { if (fn) fn(g.f); nes.frame(); g.f++; } },
    ntRow(r, nt = 0x2000) { const v = nes.ppu.vramMem; let s = ""; for (let i = 0; i < 32; i++) { const t = v[nt + r * 32 + i]; s += t >= 0x20 && t < 0x60 ? String.fromCharCode(t) : "."; } return s; },
    screenText(nt = 0x2000) { let s = ""; for (let r = 0; r < 30; r++) s += g.ntRow(r, nt) + "\n"; return s; },
    shot(path, scale = 2) {
      const W = 256 * scale, H = 240 * scale;
      const raw = Buffer.alloc((W * 3 + 1) * H);
      for (let y = 0; y < H; y++) {
        raw[y * (W * 3 + 1)] = 0;
        for (let x = 0; x < W; x++) {
          const v = last[((y / scale) | 0) * 256 + ((x / scale) | 0)];
          const o = y * (W * 3 + 1) + 1 + x * 3;
          raw[o] = v & 255; raw[o + 1] = (v >> 8) & 255; raw[o + 2] = (v >> 16) & 255;
        }
      }
      fs.writeFileSync(path, png(W, H, raw));
    },
    worst: (skip = 5) => Math.max(0, ...costs.slice(skip)),
    nmiMax: () => nmiMax,
  };
  return g;
}

function crc32(buf) {
  let c, crc = 0xFFFFFFFF;
  for (let n = 0; n < buf.length; n++) {
    c = (crc ^ buf[n]) & 0xFF;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
    crc = (crc >>> 8) ^ c;
  }
  return (crc ^ 0xFFFFFFFF) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function png(w, h, raw) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr),
    chunk("IDAT", zlib.deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}

// tiny assertion helper: collects failures, prints a summary
export function suite(name) {
  let fails = 0, passes = 0;
  return {
    ok(cond, msg) { if (cond) { passes++; console.log("  ok   " + msg); } else { fails++; console.log("  FAIL " + msg); } },
    done() { console.log(`${name}: ${passes} passed, ${fails} failed`); process.exit(fails ? 1 : 0); },
  };
}
