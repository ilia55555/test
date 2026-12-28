// Turns the web version's jets into models/*.glb. Usage: node tools/export_jets.js <built web index.html>
const { chromium } = require('playwright'), fs = require('fs');
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] }), p = await b.newPage();
  await p.goto('file://' + process.argv[2] + '?debug'); await p.waitForTimeout(1500);
  for (const [kind, file] of [['f22', 'f22'], ['mig', 'mig29']]) {
    const parts = await p.evaluate(kind => {
      const wind = (a, flip) => { if (flip) for (let i = 0; i < a.length; i += 9) for (let k = 0; k < 3; k++) [a[i + 3 + k], a[i + 6 + k]] = [a[i + 6 + k], a[i + 3 + k]]; return a; }; // mirrored halves keep facing outward
      const A = ACE, T = A.THREE; A.pick.jet = kind; A.newPlayer(0); const J = A.player.jet, root = J.root, out = [];
      root.position.set(0, 0, 0); root.quaternion.identity(); root.updateMatrixWorld(true);
      const skip = new Set([...J.flames, J.rack, A.player.cone, A.player.hung].filter(Boolean));
      const add = (o, piv, node) => {
        if (skip.has(o)) return;
        if (o.isMesh) {
          let g = o.geometry.clone(); if (g.index) g = g.toNonIndexed(); g.applyMatrix4(o.matrixWorld); if (piv) g.translate(-piv[0], -piv[1], -piv[2]);
          const m = o.material, c = m.color || { r: .4, g: .42, b: .44 }, wide = g.attributes.position.count;
          out.push({ node, piv: piv || [0, 0, 0], pos: wind([...g.attributes.position.array], o.matrixWorld.determinant() < 0),
            mat: m.onBeforeCompile.toString().includes('vO') ? 'skin' : m.type === 'MeshPhysicalMaterial' ? 'glass' : (m.metalness > .5 ? 'metal' : 'c' + c.getHexString()), col: [c.r, c.g, c.b], rough: m.roughness ?? .9, metal: m.metalness ?? 0 });
        }
        o.children.forEach(k => { const i = J.stabs.indexOf(k); if (i >= 0) { const q = k.position; add(k, [q.x, q.y, q.z], i ? 'elevator_l' : 'elevator_r'); } else add(k, piv, node); });
      };
      add(root, null, 'body'); return out;
    }, kind);
    fs.writeFileSync(`models/${file}.glb`, glb(parts)); console.log(file, parts.length, 'parts', parts.reduce((s, q) => s + q.pos.length / 9, 0), 'triangles', [...new Set(parts.map(q => q.mat))].join());
  }
  await b.close();
})();
function smooth(pos) { // face normals averaged where neighbours meet at less than 32 degrees
  const n = pos.length / 9, fn = [], at = new Map(), nor = new Float32Array(pos.length), key = i => [0, 1, 2].map(k => Math.round(pos[i * 3 + k] * 500)).join();
  for (let t = 0; t < n; t++) { const [a, b, c] = [0, 1, 2].map(k => pos.slice(t * 9 + k * 3, t * 9 + k * 3 + 3)), u = b.map((v, i) => v - a[i]), w = c.map((v, i) => v - a[i]);
    const x = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]]; fn.push(x); for (let k = 0; k < 3; k++) { const q = key(t * 3 + k); at.has(q) || at.set(q, []); at.get(q).push(t); } }
  const len = v => Math.hypot(...v) || 1, dot = (a, b) => (a[0] * b[0] + a[1] * b[1] + a[2] * b[2]) / len(a) / len(b);
  for (let i = 0; i < n * 3; i++) { const f = fn[i / 3 | 0], s = [0, 0, 0]; for (const t of at.get(key(i))) if (dot(fn[t], f) > .85) for (let k = 0; k < 3; k++) s[k] += fn[t][k]; const l = len(s); for (let k = 0; k < 3; k++) nor[i * 3 + k] = s[k] / l; }
  return nor;
}
function glb(parts) {
  const bins = [], g = { asset: { version: '2.0', generator: 'export_jets.js' }, scene: 0, scenes: [{ nodes: [0] }], nodes: [{ name: 'jet', children: [] }], meshes: [], materials: [], accessors: [], bufferViews: [], buffers: [] }; let off = 0;
  const acc = a => { const f = Float32Array.from(a), b = Buffer.from(f.buffer), lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9]; f.forEach((v, i) => { lo[i % 3] = Math.min(lo[i % 3], v); hi[i % 3] = Math.max(hi[i % 3], v); }); g.bufferViews.push({ buffer: 0, byteOffset: off, byteLength: b.length }); g.accessors.push({ bufferView: g.bufferViews.length - 1, componentType: 5126, count: f.length / 3, type: 'VEC3', min: lo, max: hi }); bins.push(b); off += b.length; return g.accessors.length - 1; };
  for (const name of new Set(parts.map(p => p.node))) {
    const P = parts.filter(p => p.node === name), prim = [];
    for (const mt of new Set(P.map(p => p.mat))) {
      const Q = P.filter(p => p.mat === mt), pos = Q.flatMap(p => p.pos); let mi = g.materials.findIndex(m => m.name === mt);
      if (mi < 0) mi = g.materials.push({ name: mt, doubleSided: true, pbrMetallicRoughness: { baseColorFactor: [...Q[0].col, 1], metallicFactor: Q[0].metal, roughnessFactor: Q[0].rough } }) - 1;
      prim.push({ attributes: { POSITION: acc(pos), NORMAL: acc(smooth(pos)) }, material: mi });
    }
    g.meshes.push({ name, primitives: prim }); g.nodes.push({ name, mesh: g.meshes.length - 1, translation: P[0].piv }); g.nodes[0].children.push(g.nodes.length - 1);
  }
  g.buffers.push({ byteLength: off }); let j = Buffer.from(JSON.stringify(g)); j = Buffer.concat([j, Buffer.alloc((4 - j.length % 4) % 4, 32)]); const body = Buffer.concat(bins), h = Buffer.alloc(20), k = Buffer.alloc(8);
  h.write('glTF', 0); h.writeUInt32LE(2, 4); h.writeUInt32LE(28 + j.length + body.length, 8); h.writeUInt32LE(j.length, 12); h.write('JSON', 16); k.writeUInt32LE(body.length, 0); k.write('BIN\0', 4); return Buffer.concat([h, j, k, body]);
}
