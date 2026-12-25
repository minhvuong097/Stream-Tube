#!/usr/bin/env node
// Generates the StreamTube app icon PNGs for iOS and macOS without any image
// tooling. The artwork mirrors assets/logo.svg: a red → magenta → violet
// gradient tile with three "tube" lines and a white play triangle.
//
// Usage: node Apple/scripts/generate_icons.mjs

import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const iconSetDir = path.resolve(__dirname, "../StreamTube/Resources/Assets.xcassets/AppIcon.appiconset");

// ---------- PNG encoding ----------

const crcTable = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  crcTable[n] = c >>> 0;
}

function crc32(buffer) {
  let c = 0xffffffff;
  for (let i = 0; i < buffer.length; i++) c = crcTable[(c ^ buffer[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const typeBytes = Buffer.from(type, "ascii");
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([typeBytes, data])), 0);
  return Buffer.concat([length, typeBytes, data, crc]);
}

function encodePNG(width, height, rgba) {
  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8; // bit depth
  header[9] = 6; // RGBA
  header[10] = 0;
  header[11] = 0;
  header[12] = 0;
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) {
    const rowStart = y * (width * 4 + 1);
    raw[rowStart] = 0; // no filter
    rgba.copy(raw, rowStart + 1, y * width * 4, (y + 1) * width * 4);
  }
  const idat = zlib.deflateSync(raw, { level: 9 });
  return Buffer.concat([
    signature,
    chunk("IHDR", header),
    chunk("IDAT", idat),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

// ---------- Vector artwork ----------

const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
const lerp = (a, b, t) => a + (b - a) * t;

function gradientColor(t) {
  const stops = [
    [0.0, [0xff, 0x5a, 0x5f]],
    [0.5, [0xf0, 0x30, 0x7e]],
    [1.0, [0x7a, 0x3c, 0xf5]],
  ];
  const clamped = clamp(t, 0, 1);
  for (let i = 0; i < stops.length - 1; i++) {
    const [aT, aC] = stops[i];
    const [bT, bC] = stops[i + 1];
    if (clamped >= aT && clamped <= bT) {
      const local = (clamped - aT) / (bT - aT);
      return [lerp(aC[0], bC[0], local), lerp(aC[1], bC[1], local), lerp(aC[2], bC[2], local)];
    }
  }
  return stops[stops.length - 1][1];
}

function distToSegment(px, py, ax, ay, bx, by) {
  const vx = bx - ax;
  const vy = by - ay;
  const wx = px - ax;
  const wy = py - ay;
  const len2 = vx * vx + vy * vy;
  const t = len2 > 0 ? clamp((wx * vx + wy * vy) / len2, 0, 1) : 0;
  const cx = ax + vx * t;
  const cy = ay + vy * t;
  return Math.hypot(px - cx, py - cy);
}

function insideTriangle(px, py, ax, ay, bx, by, cx, cy) {
  const d1 = (px - bx) * (ay - by) - (ax - bx) * (py - by);
  const d2 = (px - cx) * (by - cy) - (bx - cx) * (py - cy);
  const d3 = (px - ax) * (cy - ay) - (cx - ax) * (py - ay);
  const hasNeg = d1 < 0 || d2 < 0 || d3 < 0;
  const hasPos = d1 > 0 || d2 > 0 || d3 > 0;
  return !(hasNeg && hasPos);
}

/// Signed distance to a rounded rectangle centred at (cx, cy).
function roundedRectSDF(px, py, cx, cy, halfW, halfH, radius) {
  const qx = Math.abs(px - cx) - (halfW - radius);
  const qy = Math.abs(py - cy) - (halfH - radius);
  const outside = Math.hypot(Math.max(qx, 0), Math.max(qy, 0));
  const inside = Math.min(Math.max(qx, qy), 0);
  return outside + inside - radius;
}

// White shapes in the 64×64 viewBox.
const LINE_RADIUS = 1.8;
const PLAY_RADIUS = 2.5;
const PA = [29, 19.5];
const PB = [48.5, 32];
const PC = [29, 44.5];

/// Returns the white overlay alpha (0..1) at viewBox coordinates (x, y) in 0..64.
function whiteAlpha(x, y) {
  let alpha = 0;

  // Three horizontal capsule lines.
  const lineRanges = [
    [11, 21, 24, 0.65],
    [8, 22, 32, 0.9],
    [11, 21, 40, 0.65],
  ];
  for (const [x0, x1, ly, opacity] of lineRanges) {
    if (distToSegment(x, y, x0, ly, x1, ly) <= LINE_RADIUS) {
      alpha = Math.max(alpha, opacity);
    }
  }

  // Play triangle: filled interior plus a rounded stroke on all edges.
  if (
    insideTriangle(x, y, PA[0], PA[1], PB[0], PB[1], PC[0], PC[1]) ||
    distToSegment(x, y, PA[0], PA[1], PB[0], PB[1]) <= PLAY_RADIUS ||
    distToSegment(x, y, PB[0], PB[1], PC[0], PC[1]) <= PLAY_RADIUS ||
    distToSegment(x, y, PC[0], PC[1], PA[0], PA[1]) <= PLAY_RADIUS
  ) {
    alpha = 1;
  }
  return alpha;
}

/// Sample one point in the icon. `mac` leaves a transparent margin around a
/// rounded tile; `ios` is full-bleed (the system applies the icon mask).
function sample(u, v, mac) {
  let tx = u;
  let ty = v;
  if (mac) {
    const margin = 0.055;
    const size = 1 - margin * 2;
    const sdf = roundedRectSDF(u, v, 0.5, 0.5, size / 2, size / 2, size * 0.225);
    if (sdf > 0) return [0, 0, 0, 0];
    tx = (u - margin) / size;
    ty = (v - margin) / size;
  }

  const [r, g, b] = gradientColor((tx + ty) / 2);
  let alpha = 1;
  // Gloss highlight across the top half.
  const gloss = ty < 0.52 ? 0.28 * (1 - ty / 0.52) : 0;
  let rr = lerp(r, 255, gloss);
  let gg = lerp(g, 255, gloss);
  let bb = lerp(b, 255, gloss);

  const x64 = tx * 64;
  const y64 = ty * 64;
  const wa = whiteAlpha(x64, y64);
  if (wa > 0) {
    rr = lerp(rr, 255, wa);
    gg = lerp(gg, 255, wa);
    bb = lerp(bb, 255, wa);
  }
  return [rr, gg, bb, alpha];
}

function render(size, mac) {
  const buffer = Buffer.alloc(size * size * 4);
  const samples = size <= 32 ? 6 : 4;
  const total = samples * samples;
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      let r = 0;
      let g = 0;
      let b = 0;
      let a = 0;
      for (let sy = 0; sy < samples; sy++) {
        for (let sx = 0; sx < samples; sx++) {
          const u = (x + (sx + 0.5) / samples) / size;
          const v = (y + (sy + 0.5) / samples) / size;
          const [pr, pg, pb, pa] = sample(u, v, mac);
          r += pr * pa;
          g += pg * pa;
          b += pb * pa;
          a += pa;
        }
      }
      const index = (y * size + x) * 4;
      if (a > 0) {
        buffer[index] = Math.round(clamp(r / a, 0, 255));
        buffer[index + 1] = Math.round(clamp(g / a, 0, 255));
        buffer[index + 2] = Math.round(clamp(b / a, 0, 255));
        buffer[index + 3] = Math.round(clamp((a / total) * 255, 0, 255));
      } else {
        buffer[index] = 0;
        buffer[index + 1] = 0;
        buffer[index + 2] = 0;
        buffer[index + 3] = 0;
      }
    }
  }
  return encodePNG(size, size, buffer);
}

// ---------- Write asset catalog ----------

fs.mkdirSync(iconSetDir, { recursive: true });

function writeIcon(filename, size, mac) {
  const output = path.join(iconSetDir, filename);
  fs.writeFileSync(output, render(size, mac));
  console.log(`wrote ${filename} (${size}x${size})`);
}

writeIcon("AppIcon-ios-1024.png", 1024, false);

const macSizes = [16, 32, 128, 256, 512];
for (const base of macSizes) {
  writeIcon(`AppIcon-mac-${base}.png`, base, true);
  writeIcon(`AppIcon-mac-${base}@2x.png`, base * 2, true);
}

const images = [
  {
    filename: "AppIcon-ios-1024.png",
    idiom: "universal",
    platform: "ios",
    size: "1024x1024",
  },
];
for (const base of macSizes) {
  images.push({
    filename: `AppIcon-mac-${base}.png`,
    idiom: "mac",
    scale: "1x",
    size: `${base}x${base}`,
  });
  images.push({
    filename: `AppIcon-mac-${base}@2x.png`,
    idiom: "mac",
    scale: "2x",
    size: `${base}x${base}`,
  });
}

const contents = {
  images,
  info: { author: "xcode", version: 1 },
};
fs.writeFileSync(path.join(iconSetDir, "Contents.json"), JSON.stringify(contents, null, 2) + "\n");

// Root catalog metadata, if it doesn't exist yet.
const catalogRoot = path.resolve(iconSetDir, "..");
const rootContents = path.join(catalogRoot, "Contents.json");
if (!fs.existsSync(rootContents)) {
  fs.writeFileSync(rootContents, JSON.stringify({ info: { author: "xcode", version: 1 } }, null, 2) + "\n");
}
console.log("AppIcon.appiconset updated.");
