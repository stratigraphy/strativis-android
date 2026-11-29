// Minimal ZIP writer and reader (Store method 0 + Deflate method 8) for offline exports and full backups.
const TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) { c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; }
    t[n] = c >>> 0;
  }
  return t;
})();
function crc32(d) {
  let c = 0xFFFFFFFF;
  for (let i = 0; i < d.length; i++) { c = TABLE[(c ^ d[i]) & 0xFF] ^ (c >>> 8); }
  return (c ^ 0xFFFFFFFF) >>> 0;
}
// files: [{ name, data: Uint8Array }]
export function makeZip(files) {
  const enc = new TextEncoder();
  const now = new Date();
  const time = (now.getHours() << 11) | (now.getMinutes() << 5) | Math.floor(now.getSeconds() / 2);
  const date = ((now.getFullYear() - 1980) << 9) | ((now.getMonth() + 1) << 5) | now.getDate();
  const parts = [];
  const central = [];
  let offset = 0;
  for (const f of files) {
    const name = enc.encode(f.name);
    const data = f.data;
    const crc = crc32(data);
    const lh = new DataView(new ArrayBuffer(30));
    lh.setUint32(0, 0x04034b50, true);
    lh.setUint16(4, 20, true);
    lh.setUint16(6, 0x0800, true);
    lh.setUint16(8, 0, true);
    lh.setUint16(10, time, true);
    lh.setUint16(12, date, true);
    lh.setUint32(14, crc, true);
    lh.setUint32(18, data.length, true);
    lh.setUint32(22, data.length, true);
    lh.setUint16(26, name.length, true);
    lh.setUint16(28, 0, true);
    parts.push(new Uint8Array(lh.buffer), name, data);
    const ch = new DataView(new ArrayBuffer(46));
    ch.setUint32(0, 0x02014b50, true);
    ch.setUint16(4, 20, true);
    ch.setUint16(6, 20, true);
    ch.setUint16(8, 0x0800, true);
    ch.setUint16(10, 0, true);
    ch.setUint16(12, time, true);
    ch.setUint16(14, date, true);
    ch.setUint32(16, crc, true);
    ch.setUint32(20, data.length, true);
    ch.setUint32(24, data.length, true);
    ch.setUint16(28, name.length, true);
    ch.setUint32(42, offset, true);
    central.push(new Uint8Array(ch.buffer), name);
    offset += 30 + name.length + data.length;
  }
  let csize = 0;
  for (const c of central) { csize += c.length; }
  const end = new DataView(new ArrayBuffer(22));
  end.setUint32(0, 0x06054b50, true);
  end.setUint16(8, files.length, true);
  end.setUint16(10, files.length, true);
  end.setUint32(12, csize, true);
  end.setUint32(16, offset, true);
  const all = parts.concat(central, [new Uint8Array(end.buffer)]);
  let total = 0;
  for (const a of all) { total += a.length; }
  const out = new Uint8Array(total);
  let p = 0;
  for (const a of all) { out.set(a, p); p += a.length; }
  return out;
}

// Pure-JS RFC 1951 raw-deflate fallback (used when DecompressionStream is unavailable)
const FIXED_LIT = (() => {
  const l = new Uint8Array(288);
  l.fill(8, 0, 144); l.fill(9, 144, 256); l.fill(7, 256, 280); l.fill(8, 280, 288);
  return buildHuff(l);
})();
const FIXED_DIST = (() => { const l = new Uint8Array(32); l.fill(5); return buildHuff(l); })();
const LEN_BASE = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
const LEN_EXT = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
const DIST_BASE = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
const DIST_EXT = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];
const CL_ORDER = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

function buildHuff(lengths) {
  const count = new Int32Array(16);
  for (let i = 0; i < lengths.length; i++) { if (lengths[i]) { count[lengths[i]]++; } }
  const offs = new Int32Array(16);
  let sum = 0;
  for (let b = 1; b <= 15; b++) { offs[b] = sum; sum += count[b]; }
  const syms = new Int32Array(lengths.length);
  for (let i = 0; i < lengths.length; i++) {
    const len = lengths[i];
    if (len) { syms[offs[len]++] = i; }
  }
  return { count, syms };
}

function inflateRawJs(src, hintSize) {
  let out = new Uint8Array(Math.max(256, hintSize || src.length * 3));
  let op = 0, bp = 0;
  const ensure = (n) => {
    if (op + n <= out.length) { return; }
    const next = new Uint8Array(Math.max(out.length * 2, op + n));
    next.set(out.subarray(0, op));
    out = next;
  };
  const bits = (n) => {
    let v = 0;
    for (let i = 0; i < n; i++) {
      v |= ((src[bp >> 3] >>> (bp & 7)) & 1) << i;
      bp++;
    }
    return v;
  };
  const decode = (h) => {
    let c = 0, first = 0, idx = 0;
    for (let len = 1; len <= 15; len++) {
      c |= (src[bp >> 3] >>> (bp & 7)) & 1;
      bp++;
      const cnt = h.count[len];
      if (c - first < cnt) { return h.syms[idx + (c - first)]; }
      idx += cnt;
      first = (first + cnt) << 1;
      c <<= 1;
    }
    throw new Error('corrupt deflate stream');
  };
  let bfinal = 0;
  while (!bfinal) {
    bfinal = bits(1);
    const btype = bits(2);
    if (btype === 0) {
      bp = (bp + 7) & ~7;
      const bytePos = bp >> 3;
      const len = src[bytePos] | (src[bytePos + 1] << 8);
      ensure(len);
      out.set(src.subarray(bytePos + 4, bytePos + 4 + len), op);
      op += len;
      bp = (bytePos + 4 + len) << 3;
    } else if (btype === 1 || btype === 2) {
      let litH = FIXED_LIT, distH = FIXED_DIST;
      if (btype === 2) {
        const hlit = bits(5) + 257, hdist = bits(5) + 1, hclen = bits(4) + 4;
        const cl = new Uint8Array(19);
        for (let i = 0; i < hclen; i++) { cl[CL_ORDER[i]] = bits(3); }
        const clH = buildHuff(cl);
        const lens = new Uint8Array(hlit + hdist);
        for (let i = 0; i < lens.length;) {
          const s = decode(clH);
          if (s < 16) { lens[i++] = s; }
          else if (s === 16) { const r = bits(2) + 3, prev = lens[i - 1]; for (let k = 0; k < r; k++) { lens[i++] = prev; } }
          else if (s === 17) { const r = bits(3) + 3; for (let k = 0; k < r; k++) { lens[i++] = 0; } }
          else { const r = bits(7) + 11; for (let k = 0; k < r; k++) { lens[i++] = 0; } }
        }
        litH = buildHuff(lens.subarray(0, hlit));
        distH = buildHuff(lens.subarray(hlit));
      }
      for (;;) {
        const s = decode(litH);
        if (s === 256) { break; }
        if (s < 256) {
          ensure(1);
          out[op++] = s;
        } else {
          const li = s - 257;
          const length = LEN_BASE[li] + bits(LEN_EXT[li]);
          const di = decode(distH);
          const dist = DIST_BASE[di] + bits(DIST_EXT[di]);
          ensure(length);
          for (let k = 0; k < length; k++) { out[op] = out[op - dist]; op++; }
        }
      }
    } else {
      throw new Error('invalid deflate block');
    }
  }
  return out.subarray(0, op);
}

async function inflateRaw(raw, uncompSize) {
  if (typeof DecompressionStream === 'function' && typeof Response === 'function' && typeof Blob === 'function') {
    const ds = new DecompressionStream('deflate-raw');
    const ab = await new Response(new Blob([raw]).stream().pipeThrough(ds)).arrayBuffer();
    return new Uint8Array(ab);
  }
  return inflateRawJs(raw, uncompSize);
}

/**
 * Reads a ZIP archive (Uint8Array or ArrayBuffer) and returns [{ name, data: Uint8Array }].
 * Supports Store (method 0, written by makeZip) and Deflate (method 8, written by R / standard zip tools).
 */
export async function readZip(input) {
  const bytes = input instanceof Uint8Array ? input : new Uint8Array(input);
  if (bytes.length < 22) { throw new Error('not a valid ZIP archive'); }
  const dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  let eocd = -1;
  const minPos = Math.max(0, bytes.length - 65557);
  for (let i = bytes.length - 22; i >= minPos; i--) {
    if (dv.getUint32(i, true) === 0x06054b50) { eocd = i; break; }
  }
  if (eocd < 0) { throw new Error('not a valid ZIP archive'); }
  const count = dv.getUint16(eocd + 10, true);
  let pos = dv.getUint32(eocd + 16, true);
  const dec = new TextDecoder('utf-8');
  const out = [];
  for (let i = 0; i < count; i++) {
    if (pos + 46 > bytes.length || dv.getUint32(pos, true) !== 0x02014b50) {
      throw new Error('corrupt ZIP directory');
    }
    const method = dv.getUint16(pos + 10, true);
    const compSize = dv.getUint32(pos + 20, true);
    const uncompSize = dv.getUint32(pos + 24, true);
    const nameLen = dv.getUint16(pos + 28, true);
    const extraLen = dv.getUint16(pos + 30, true);
    const commentLen = dv.getUint16(pos + 32, true);
    const localOff = dv.getUint32(pos + 42, true);
    const name = dec.decode(bytes.subarray(pos + 46, pos + 46 + nameLen)).replace(/\\/g, '/');
    pos += 46 + nameLen + extraLen + commentLen;
    if (!name || name.endsWith('/')) { continue; }
    if (localOff + 30 > bytes.length || dv.getUint32(localOff, true) !== 0x04034b50) {
      throw new Error('corrupt ZIP entry: ' + name);
    }
    const lNameLen = dv.getUint16(localOff + 26, true);
    const lExtraLen = dv.getUint16(localOff + 28, true);
    const dataOff = localOff + 30 + lNameLen + lExtraLen;
    const raw = bytes.subarray(dataOff, dataOff + compSize);
    let data;
    if (method === 0) {
      data = raw.slice();
    } else if (method === 8) {
      data = await inflateRaw(raw, uncompSize);
    } else {
      throw new Error('unsupported ZIP compression method ' + method);
    }
    out.push({ name, data });
  }
  return out;
}
