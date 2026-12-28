// Writes the raw height field of the web version's terrain (float32, N x N) and the spawn point.
// Usage: node tools/bake_base.js <web game.js> <out dir>
const fs = require('fs'), src = fs.readFileSync(process.argv[2], 'utf8'), out = process.argv[3];
const a = src.indexOf('const PERM ='), b = src.indexOf('const forestAt');
const c = src.indexOf('const spawn = (() =>'), d = src.indexOf('})();', c) + 5;
const f = new Function(`const TOUCH=false, clamp=(v,a=-1,b=1)=>Math.max(a,Math.min(b,v)), lerp=(a,b,t)=>a+(b-a)*t, sstep=(a,b,x)=>{x=Math.max(0,Math.min(1,(x-a)/(b-a)));return x*x*(3-2*x)};
${src.slice(a, b)}
const groundAt=(x,z)=>Math.max(0,heightAt(x,z)); ${src.slice(c, d)} return {heightAt,spawn,fbm};`)();
const N = 2048, CELL = 20, S = f.spawn, h = new Float32Array(N * N), w = new Float32Array(N * N);
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
  const x = S.x + (i - N / 2) * CELL, z = S.z + (j - N / 2) * CELL, k = j * N + i;
  h[k] = f.heightAt(x, z); w[k] = f.fbm(x / 900 + 40, z / 900, 2);
}
fs.writeFileSync(out + '/h.f32', Buffer.from(h.buffer)); fs.writeFileSync(out + '/w.f32', Buffer.from(w.buffer));
fs.writeFileSync(out + '/spawn.json', JSON.stringify(S)); console.log(S);
