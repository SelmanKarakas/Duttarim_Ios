// App Store rejects an app icon with an alpha channel. This rewrites a PNG as
// opaque RGB (colour type 2), compositing any transparency onto white.
// node tools/flatten-icon.cjs [path]   (default: the iOS AppIcon)
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const file = process.argv[2] || path.join(__dirname, "../ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png");
const buf = fs.readFileSync(file);

// Read the chunks.
let pos = 8, width, height, depth, type, idat = [];
while (pos < buf.length) {
  const len = buf.readUInt32BE(pos), name = buf.toString("ascii", pos + 4, pos + 8), data = buf.subarray(pos + 8, pos + 8 + len);
  if (name === "IHDR") { width = data.readUInt32BE(0); height = data.readUInt32BE(4); depth = data[8]; type = data[9]; if (data[12]) throw new Error("Interlaced PNG not supported"); }
  if (name === "IDAT") idat.push(data);
  pos += 12 + len;
}
if (depth !== 8) throw new Error("Only 8-bit PNGs are supported");
if (type === 2) { console.log("already RGB:", file); process.exit(0); }
const channels = { 6: 4, 2: 3, 0: 1, 4: 2 }[type];
if (!channels) throw new Error("Unsupported PNG colour type " + type);

// Undo the row filters.
const raw = zlib.inflateSync(Buffer.concat(idat));
const stride = width * channels, px = Buffer.alloc(height * stride);
for (let y = 0; y < height; y++) {
  const f = raw[y * (stride + 1)], row = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
  for (let x = 0; x < stride; x++) {
    const a = x >= channels ? px[y * stride + x - channels] : 0;
    const b = y > 0 ? px[(y - 1) * stride + x] : 0;
    const c = x >= channels && y > 0 ? px[(y - 1) * stride + x - channels] : 0;
    let v = row[x];
    if (f === 1) v += a; else if (f === 2) v += b; else if (f === 3) v += (a + b) >> 1;
    else if (f === 4) { const p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c); v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
    px[y * stride + x] = v & 255;
  }
}

// Composite onto white and write RGB rows with filter 0.
const out = Buffer.alloc(height * (width * 3 + 1));
for (let y = 0; y < height; y++) {
  out[y * (width * 3 + 1)] = 0;
  for (let x = 0; x < width; x++) {
    const i = y * stride + x * channels, o = y * (width * 3 + 1) + 1 + x * 3;
    const gray = channels <= 2;
    const r = px[i], g = gray ? px[i] : px[i + 1], bl = gray ? px[i] : px[i + 2];
    const al = channels === 4 ? px[i + 3] : channels === 2 ? px[i + 1] : 255;
    out[o] = Math.round((r * al + 255 * (255 - al)) / 255);
    out[o + 1] = Math.round((g * al + 255 * (255 - al)) / 255);
    out[o + 2] = Math.round((bl * al + 255 * (255 - al)) / 255);
  }
}
const crcTable = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
const crc = (b) => { let c = 0xffffffff; for (const v of b) c = crcTable[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (name, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const nd = Buffer.concat([Buffer.from(name, "ascii"), data]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(nd)); return Buffer.concat([len, nd, c]); };
const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(width, 0); ihdr.writeUInt32BE(height, 4); ihdr[8] = 8; ihdr[9] = 2;
fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr), chunk("IDAT", zlib.deflateSync(out, { level: 9 })), chunk("IEND", Buffer.alloc(0))]));
console.log("flattened to RGB:", file);
