// AR Studio UI: camera (phone via FileKit or webcam) + ArUco tracking + three.js content.
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { OBJLoader } from 'three/examples/jsm/loaders/OBJLoader.js';
import { STLLoader } from 'three/examples/jsm/loaders/STLLoader.js';
import { FBXLoader } from 'three/examples/jsm/loaders/FBXLoader.js';
import { PLYLoader } from 'three/examples/jsm/loaders/PLYLoader.js';
import qrcode from 'qrcode-generator';

const $ = (id) => document.getElementById(id);
const AR = window.AR, POS = window.POS;
const DICT = 'ARUCO_MIP_36h12';
const MARKERS = 6;
const IS_WIN = navigator.userAgent.includes('Windows');
const FRAME_URL = IS_WIN ? 'http://arcam.localhost/frame' : 'arcam://localhost/frame';
const invoke = (...a) => window.__TAURI__?.core?.invoke?.(...a);

// ---------------------------------------------------------------- status
function setStatus(text, cls = '') { const s = $('status'); s.textContent = text; s.className = `status ${cls}`; }
function hint(text) { const h = $('hint'); h.textContent = text || ''; h.style.display = text ? 'block' : 'none'; }

// ---------------------------------------------------------------- frame sources
const videoCanvas = $('video');
const vctx = videoCanvas.getContext('2d');
const detectCanvas = document.createElement('canvas');
const dctx = detectCanvas.getContext('2d', { willReadFrequently: true });
let source = 'phone', webcamStream = null, webcamVideo = null, phoneSeq = 0, phoneBusy = false, lastFrameAt = 0;

async function startWebcam() {
  stopWebcam();
  try {
    webcamStream = await navigator.mediaDevices.getUserMedia({ video: { width: { ideal: 1280 }, height: { ideal: 720 } }, audio: false });
    webcamVideo = document.createElement('video');
    webcamVideo.muted = true; webcamVideo.playsInline = true; webcamVideo.srcObject = webcamStream;
    await webcamVideo.play();
    setStatus('وب‌کم فعال است', 'ok');
  } catch (e) { setStatus('وب‌کم در دسترس نیست: ' + (e.message || e), 'bad'); }
}
function stopWebcam() { webcamStream?.getTracks().forEach((t) => t.stop()); webcamStream = null; webcamVideo = null; }

async function pullPhoneFrame() {
  if (phoneBusy) return; phoneBusy = true;
  try {
    const r = await fetch(`${FRAME_URL}?after=${phoneSeq}`, { cache: 'no-store' });
    if (r.status === 200) {
      phoneSeq = Number(r.headers.get('x-seq')) || phoneSeq + 1;
      const bmp = await createImageBitmap(await r.blob());
      drawFrame(bmp); bmp.close?.();
    }
  } catch { /* backend not ready */ } finally { phoneBusy = false; }
}

function setSource(s) {
  source = s;
  $('srcPhone').classList.toggle('active', s === 'phone');
  $('srcWebcam').classList.toggle('active', s === 'webcam');
  if (s === 'webcam') { $('pair').classList.add('hidden'); startWebcam(); } else { stopWebcam(); lastFrameAt = 0; refreshLink(); }
}
$('srcPhone').onclick = () => setSource('phone');
$('srcWebcam').onclick = () => setSource('webcam');

// ---------------------------------------------------------------- pairing QR
let lastPayload = '';
function drawQr(text) {
  if (text === lastPayload) return; lastPayload = text;
  const q = qrcode(0, 'M'); q.addData(text); q.make();
  const n = q.getModuleCount(), cell = Math.floor(260 / (n + 2)), c = $('qr');
  c.width = c.height = cell * (n + 2);
  const x = c.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, c.width, c.height); x.fillStyle = '#000';
  for (let r = 0; r < n; r++) for (let k = 0; k < n; k++) if (q.isDark(r, k)) x.fillRect((k + 1) * cell, (r + 1) * cell, cell, cell);
}
async function refreshLink() {
  let info;
  try { info = await invoke('link_info'); } catch { info = null; }
  if (!info) { $('pairMeta').textContent = 'Desktop backend not available (open the installed app).'; return; }
  drawQr(info.payload);
  $('pairMeta').textContent = `USB: ${info.usb ? 'ready ✔' : 'not detected'} · Wi-Fi: ${info.hosts.filter((h) => h !== '127.0.0.1').join(', ') || '—'} · port ${info.port}`;
  if (source !== 'phone') return;
  const live = performance.now() - lastFrameAt < 2500;
  $('pair').classList.toggle('hidden', live);
  if (live) setStatus(`گوشی وصل است${info.usb ? ' (USB فعال)' : ''}`, 'ok');
  else setStatus(info.connected ? 'گوشی وصل شد؛ در انتظار تصویر…' : 'در انتظار اسکن QR با FileKit…');
}
setInterval(refreshLink, 1500);

// ---------------------------------------------------------------- three.js
const glCanvas = $('gl');
const renderer = new THREE.WebGLRenderer({ canvas: glCanvas, alpha: true, antialias: true, preserveDrawingBuffer: true });
renderer.outputColorSpace = THREE.SRGBColorSpace;
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(45, 16 / 9, 0.01, 1000);
scene.add(new THREE.HemisphereLight(0xffffff, 0x445566, 2.2));
const sun = new THREE.DirectionalLight(0xffffff, 1.6); sun.position.set(1, 2, 3); scene.add(sun);
const anchors = [];
for (let i = 0; i < MARKERS; i++) {
  const a = new THREE.Group(); a.matrixAutoUpdate = false; a.visible = false; a.userData = { seen: 0, pos: new THREE.Vector3(), quat: new THREE.Quaternion(), init: false };
  scene.add(a); anchors.push(a);
}
const clock = new THREE.Clock();
const mixers = new Set();

const detectors = [new AR.Detector({ dictionaryName: DICT }), new AR.Detector({ dictionaryName: 'ARUCO_4X4_50' })];
let posit = null, positFocal = 0;

function drawFrame(img) {
  const w = img.videoWidth || img.width, h = img.videoHeight || img.height;
  if (!w || !h) return;
  if (videoCanvas.width !== w || videoCanvas.height !== h) {
    videoCanvas.width = glCanvas.width = w; videoCanvas.height = glCanvas.height = h;
    renderer.setSize(w, h, false);
  }
  vctx.drawImage(img, 0, 0, w, h);
  lastFrameAt = performance.now();
  // tracking on a smaller copy
  const dw = Math.min(800, w), dh = Math.round(h * dw / w);
  if (detectCanvas.width !== dw || detectCanvas.height !== dh) { detectCanvas.width = dw; detectCanvas.height = dh; }
  dctx.drawImage(img, 0, 0, dw, dh);
  track(dctx.getImageData(0, 0, dw, dh), dw, dh);
}

const S = new THREE.Matrix4().makeScale(1, 1, -1);
function track(imageData, w, h) {
  const f = w; // approximate focal length in pixels
  if (!posit || positFocal !== f) { posit = new POS.Posit(1, f); positFocal = f; }
  camera.fov = 2 * Math.atan(h / 2 / f) * 180 / Math.PI; camera.aspect = w / h; camera.updateProjectionMatrix();
  let markers = [];
  for (const d of detectors) { try { const seen = new Set(markers.map((m) => m.id)); markers.push(...d.detect(imageData).filter((m) => !seen.has(m.id))); } catch { /* ignore */ } }
  const now = performance.now();
  for (const m of markers) {
    if (m.id < 0 || m.id >= MARKERS) continue;
    const pts = m.corners.map((c) => ({ x: c.x - w / 2, y: h / 2 - c.y }));
    const pose = posit.pose(pts);
    const r = pose.bestRotation, t = pose.bestTranslation;
    const R = new THREE.Matrix4().set(r[0][0], r[0][1], r[0][2], 0, r[1][0], r[1][1], r[1][2], 0, r[2][0], r[2][1], r[2][2], 0, 0, 0, 0, 1);
    const M = S.clone().multiply(R).multiply(S);
    const q = new THREE.Quaternion().setFromRotationMatrix(M);
    const p = new THREE.Vector3(t[0], t[1], -t[2]);
    const a = anchors[m.id], u = a.userData;
    if (!u.init || now - u.seen > 400) { u.pos.copy(p); u.quat.copy(q); u.init = true; }
    else { u.pos.lerp(p, 0.55); u.quat.slerp(q, 0.55); }
    u.seen = now;
    a.matrix.compose(u.pos, u.quat, new THREE.Vector3(1, 1, 1));
    a.matrixWorldNeedsUpdate = true;
  }
  let any = false;
  for (const a of anchors) { a.visible = now - a.userData.seen < 300; any ||= a.visible; }
  updateAudio();
  const seenIds = anchors.map((a, i) => a.visible ? i : -1).filter((i) => i >= 0);
  const empty = seenIds.filter((i) => !items.some((it) => it.visible && it.marker === i));
  if (any && empty.length) { hint(`مارکر #${empty.join(', #')} دیده شد ولی آیتمی به آن وصل نیست — از پنل، شمارهٔ مارکر آیتم را تنظیم کنید.`); return; }
  if (!any && lastFrameAt) hint('مارکر دیده نمی‌شود — از دکمهٔ «مارکرها» یکی را نمایش دهید یا چاپ کنید.'); else hint('');
}

function loop() {
  requestAnimationFrame(loop);
  if (source === 'webcam' && webcamVideo?.readyState >= 2) drawFrame(webcamVideo);
  else if (source === 'phone') pullPhoneFrame();
  const dt = clock.getDelta();
  for (const m of mixers) m.update(dt);
  for (const it of items) it.spin && it.obj && (it.obj.rotation.z += dt * it.spin);
  renderer.render(scene, camera);
}

// ---------------------------------------------------------------- content library
const db = await new Promise((res, rej) => {
  const r = indexedDB.open('arstudio', 1);
  r.onupgradeneeded = () => r.result.createObjectStore('items', { keyPath: 'id' });
  r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error);
});
const idb = (mode, fn) => new Promise((res, rej) => { const tx = db.transaction('items', mode); const q = fn(tx.objectStore('items')); tx.oncomplete = () => res(q?.result); tx.onerror = () => rej(tx.error); });
const items = [];

const EXT = (n) => (n.split('.').pop() || '').toLowerCase();
function kindOf(file) {
  const t = file.type || '', e = EXT(file.name || '');
  if (t.startsWith('image/') || ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'svg', 'avif'].includes(e)) return 'image';
  if (t.startsWith('video/') || ['mp4', 'webm', 'mov', 'mkv', 'm4v', 'ogv'].includes(e)) return 'video';
  if (t.startsWith('audio/') || ['mp3', 'wav', 'ogg', 'm4a', 'aac', 'flac'].includes(e)) return 'audio';
  if (['glb', 'gltf', 'obj', 'stl', 'fbx', 'ply'].includes(e)) return 'model';
  if (t.startsWith('text/') || ['txt', 'md', 'json', 'csv', 'log', 'xml', 'html', 'js', 'css', 'py', 'ini'].includes(e)) return 'text';
  return 'file';
}
const ICON = { image: '🖼️', video: '🎬', audio: '🎵', model: '🧊', text: '📄', file: '📦', note: '🅣', cube: '🧊', sphere: '⚪', arrow: '⬆' };
const fmtSize = (n) => n > 1048576 ? `${(n / 1048576).toFixed(1)} MB` : `${Math.max(1, Math.round(n / 1024))} KB`;

function cardTexture(title, lines, icon, color = '#19c3ff') {
  const c = document.createElement('canvas'); c.width = 1024; c.height = 640;
  const x = c.getContext('2d');
  const g = x.createLinearGradient(0, 0, 1024, 640); g.addColorStop(0, '#121a2e'); g.addColorStop(1, '#1d2a4d');
  x.fillStyle = g; x.beginPath(); x.roundRect(0, 0, 1024, 640, 48); x.fill();
  x.strokeStyle = color; x.lineWidth = 10; x.stroke();
  x.font = '120px "Segoe UI Emoji", sans-serif'; x.textAlign = 'center'; x.fillStyle = '#fff'; x.fillText(icon, 512, 170);
  x.font = 'bold 56px "Segoe UI", Tahoma, sans-serif'; x.fillStyle = color;
  x.direction = 'auto'; x.fillText(title.length > 30 ? title.slice(0, 29) + '…' : title, 512, 270);
  x.font = '38px "Segoe UI", Tahoma, monospace'; x.fillStyle = '#dfe6f5'; x.textAlign = 'left';
  lines.slice(0, 7).forEach((l, i) => x.fillText(l.length > 46 ? l.slice(0, 45) + '…' : l, 60, 350 + i * 44));
  const tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace; return { tex, aspect: 1024 / 640 };
}
function noteTexture(text, color) {
  const c = document.createElement('canvas'); c.width = 1024; c.height = 512;
  const x = c.getContext('2d'); x.fillStyle = '#000a'; x.beginPath(); x.roundRect(0, 0, 1024, 512, 40); x.fill();
  x.fillStyle = color; x.textAlign = 'center'; x.textBaseline = 'middle';
  const lines = String(text || ' ').split('\n').slice(0, 4);
  const size = Math.min(160, Math.floor(900 / Math.max(...lines.map((l) => l.length), 1) * 1.8), Math.floor(440 / lines.length));
  x.font = `bold ${size}px "Segoe UI", Tahoma, sans-serif`;
  lines.forEach((l, i) => x.fillText(l, 512, 256 + (i - (lines.length - 1) / 2) * size * 1.15));
  const tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace; return { tex, aspect: 2 };
}
function plane(tex, aspect) {
  const w = aspect >= 1 ? 1 : aspect, h = aspect >= 1 ? 1 / aspect : 1;
  return new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ map: tex, transparent: true, side: THREE.DoubleSide, toneMapped: false }));
}
function fitModel(obj) {
  const box = new THREE.Box3().setFromObject(obj), size = box.getSize(new THREE.Vector3()), center = box.getCenter(new THREE.Vector3());
  const s = 1 / Math.max(size.x, size.y, size.z, 1e-6);
  const wrap = new THREE.Group(); obj.position.sub(center).add(new THREE.Vector3(0, size.y / 2, 0)); wrap.add(obj); wrap.scale.setScalar(s);
  const up = new THREE.Group(); up.rotation.x = Math.PI / 2; up.add(wrap); // model Y-up -> marker normal
  return up;
}

async function buildObject(it) {
  const url = it.blob ? (it.url ||= URL.createObjectURL(it.blob)) : null;
  switch (it.kind) {
    case 'image': {
      const tex = await new THREE.TextureLoader().loadAsync(url); tex.colorSpace = THREE.SRGBColorSpace;
      return plane(tex, tex.image.width / tex.image.height);
    }
    case 'video': {
      const v = document.createElement('video'); v.src = url; v.loop = true; v.muted = it.muted ?? true; v.playsInline = true; v.crossOrigin = 'anonymous';
      await new Promise((r) => { v.onloadedmetadata = r; v.onerror = r; });
      it.media = v; v.play().catch(() => {});
      const tex = new THREE.VideoTexture(v); tex.colorSpace = THREE.SRGBColorSpace;
      return plane(tex, (v.videoWidth || 16) / (v.videoHeight || 9));
    }
    case 'audio': {
      const a = new Audio(url); a.loop = true; it.media = a;
      const { tex, aspect } = cardTexture(it.name, ['▶ پخش هنگام دیدن مارکر', fmtSize(it.size)], '🎵', '#7c5cff');
      return plane(tex, aspect);
    }
    case 'model': {
      const e = EXT(it.name), buf = await it.blob.arrayBuffer();
      let obj;
      if (e === 'glb' || e === 'gltf') {
        const g = await new GLTFLoader().parseAsync(e === 'gltf' ? new TextDecoder().decode(buf) : buf, '');
        obj = g.scene;
        if (g.animations?.length) { const mx = new THREE.AnimationMixer(obj); g.animations.forEach((c) => mx.clipAction(c).play()); mixers.add(mx); it.mixer = mx; }
      } else if (e === 'fbx') {
        obj = new FBXLoader().parse(buf, '');
        if (obj.animations?.length) { const mx = new THREE.AnimationMixer(obj); obj.animations.forEach((c) => mx.clipAction(c).play()); mixers.add(mx); it.mixer = mx; }
      } else if (e === 'obj') obj = new OBJLoader().parse(new TextDecoder().decode(buf));
      else {
        const geo = e === 'stl' ? new STLLoader().parse(buf) : new PLYLoader().parse(buf); geo.computeVertexNormals();
        obj = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ color: it.color || '#19c3ff', vertexColors: !!geo.attributes.color, metalness: .1, roughness: .6 }));
        obj.rotation.x = -Math.PI / 2; // STL/PLY are usually Z-up
      }
      return fitModel(obj);
    }
    case 'text': {
      const txt = it.size < 300000 ? await it.blob.text() : '';
      const { tex, aspect } = cardTexture(it.name, txt.split(/\r?\n/).filter((l) => l.trim()), '📄');
      return plane(tex, aspect);
    }
    case 'note': { const { tex, aspect } = noteTexture(it.text, it.color || '#ffe14d'); return plane(tex, aspect); }
    case 'cube': return fitModel(new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshStandardMaterial({ color: it.color || '#19c3ff', metalness: .2, roughness: .4 })));
    case 'sphere': return fitModel(new THREE.Mesh(new THREE.SphereGeometry(.5, 48, 32), new THREE.MeshStandardMaterial({ color: it.color || '#ff5f8f', metalness: .3, roughness: .3 })));
    case 'arrow': {
      const g = new THREE.Group(), mat = new THREE.MeshStandardMaterial({ color: it.color || '#2bd67b' });
      const shaft = new THREE.Mesh(new THREE.CylinderGeometry(.08, .08, .7, 24), mat); shaft.position.y = .35;
      const head = new THREE.Mesh(new THREE.ConeGeometry(.2, .3, 24), mat); head.position.y = .85; g.add(shaft, head); return fitModel(g);
    }
    default: {
      const { tex, aspect } = cardTexture(it.name, [fmtSize(it.size || 0), it.mime || 'file'], '📦');
      return plane(tex, aspect);
    }
  }
}

function applyTransform(it) {
  if (!it.holder) return;
  const h = it.holder;
  if (h.parent !== anchors[it.marker]) anchors[it.marker].add(h);
  h.visible = it.visible;
  h.scale.setScalar(it.scale);
  h.position.set(it.dx, it.dy, it.lift);
  h.rotation.set(it.flip ? Math.PI : 0, 0, THREE.MathUtils.degToRad(it.rot));
  if (it.obj) it.obj.rotation.x = THREE.MathUtils.degToRad(it.tilt) + (it.obj.userData.baseX || 0);
}
function updateAudio() {
  for (const it of items) {
    if (!it.media) continue;
    const show = it.visible && anchors[it.marker].visible;
    if (it.kind === 'audio' || (it.kind === 'video' && !it.muted)) {
      if (show && it.media.paused && !it.paused) it.media.play().catch(() => {});
      else if (!show && !it.media.paused && it.kind === 'audio') it.media.pause();
    }
  }
}

const SAVED = ['id', 'name', 'kind', 'mime', 'size', 'blob', 'marker', 'scale', 'rot', 'tilt', 'lift', 'dx', 'dy', 'flip', 'visible', 'text', 'color', 'muted', 'spin', 'created'];
const save = (it) => idb('readwrite', (s) => s.put(Object.fromEntries(SAVED.map((k) => [k, it[k]]))));

async function addItem(base) {
  const it = Object.assign({ id: crypto.randomUUID(), marker: 0, scale: 1, rot: 0, tilt: 0, lift: 0, dx: 0, dy: 0, flip: false, visible: true, spin: 0, created: Date.now() }, base);
  items.push(it); await mount(it); await save(it); renderList();
}
async function mount(it) {
  try {
    it.obj = await buildObject(it); it.obj.userData.baseX = it.obj.rotation.x;
    it.holder = new THREE.Group(); it.holder.add(it.obj); applyTransform(it);
  } catch (e) { it.error = e.message || String(e); console.error(e); }
}
function unmount(it) {
  it.holder?.removeFromParent();
  it.holder?.traverse((o) => { o.geometry?.dispose?.(); const m = o.material; (Array.isArray(m) ? m : m ? [m] : []).forEach((mm) => { mm.map?.dispose?.(); mm.dispose?.(); }); });
  it.media?.pause(); if (it.mixer) mixers.delete(it.mixer); if (it.url) URL.revokeObjectURL(it.url);
}
async function removeItem(it) { unmount(it); items.splice(items.indexOf(it), 1); await idb('readwrite', (s) => s.delete(it.id)); renderList(); }

async function addFiles(files) {
  for (const f of files) {
    const kind = kindOf(f);
    const flat = ['image', 'video', 'audio', 'text', 'file'].includes(kind);
    await addItem({ name: f.name || 'file', kind, mime: f.type, size: f.size, blob: f, tilt: flat ? 0 : 0, color: '#19c3ff' });
  }
}

// ---------------------------------------------------------------- list UI
function slider(label, min, max, step, value, unit, on) {
  const l = document.createElement('span'); l.textContent = label;
  const r = document.createElement('input'); r.type = 'range'; r.min = min; r.max = max; r.step = step; r.value = value;
  const v = document.createElement('span'); v.className = 'val'; v.textContent = value + unit;
  r.oninput = () => { v.textContent = r.value + unit; on(Number(r.value)); };
  return [l, r, v];
}
function btn(text, on, cls = 'ghost small') { const b = document.createElement('button'); b.className = cls; b.textContent = text; b.onclick = on; return b; }

function renderList() {
  const list = $('items'); list.replaceChildren();
  $('empty').style.display = items.length ? 'none' : 'block';
  for (const it of items) {
    const el = document.createElement('div'); el.className = `item${it.visible ? '' : ' off'}`;
    const head = document.createElement('div'); head.className = 'item-head';
    const th = document.createElement('div'); th.className = 'thumb';
    if (it.kind === 'image' && it.url) th.style.backgroundImage = `url("${it.url}")`; else th.textContent = ICON[it.kind] || '📦';
    const nm = document.createElement('div'); nm.className = 'item-name';
    const b = document.createElement('b'); b.textContent = it.kind === 'note' ? it.text : it.name;
    const sp = document.createElement('span'); sp.textContent = it.error ? `خطا: ${it.error}` : `${it.kind}${it.size ? ' · ' + fmtSize(it.size) : ''}`;
    nm.append(b, sp); head.append(th, nm);

    const ctr = document.createElement('div'); ctr.className = 'item-ctrls';
    const mLabel = document.createElement('span'); mLabel.textContent = 'مارکر';
    const sel = document.createElement('select');
    for (let i = 0; i < MARKERS; i++) sel.add(new Option(`#${i}`, i, false, i === it.marker));
    sel.onchange = () => { it.marker = Number(sel.value); applyTransform(it); save(it); };
    ctr.append(mLabel, sel, document.createElement('span'));
    const upd = (k) => (v) => { it[k] = v; applyTransform(it); save(it); };
    ctr.append(...slider('اندازه', 0.1, 6, 0.05, it.scale, '×', upd('scale')));
    ctr.append(...slider('چرخش', -180, 180, 1, it.rot, '°', upd('rot')));
    ctr.append(...slider('شیب', -90, 90, 1, it.tilt, '°', upd('tilt')));
    ctr.append(...slider('ارتفاع', -1, 3, 0.02, it.lift, '', upd('lift')));
    ctr.append(...slider('افقی', -2, 2, 0.02, it.dx, '', upd('dx')));
    ctr.append(...slider('عمودی', -2, 2, 0.02, it.dy, '', upd('dy')));
    ctr.append(...slider('گردش خودکار', 0, 3, 0.1, it.spin, '', (v) => { it.spin = v; save(it); }));
    if (it.kind === 'note') {
      const l = document.createElement('span'); l.textContent = 'متن';
      const t = document.createElement('input'); t.type = 'text'; t.value = it.text;
      t.onchange = async () => { it.text = t.value; unmount(it); await mount(it); save(it); b.textContent = it.text; };
      ctr.append(l, t, document.createElement('span'));
    }
    if (['note', 'cube', 'sphere', 'arrow', 'model'].includes(it.kind) && !(it.kind === 'model' && !['stl', 'ply'].includes(EXT(it.name)))) {
      const l = document.createElement('span'); l.textContent = 'رنگ';
      const c = document.createElement('input'); c.type = 'color'; c.value = it.color || '#19c3ff';
      c.onchange = async () => { it.color = c.value; unmount(it); await mount(it); save(it); };
      ctr.append(l, c, document.createElement('span'));
    }

    const bt = document.createElement('div'); bt.className = 'item-btns';
    bt.append(btn(it.visible ? '👁 مخفی' : '👁 نمایش', () => { it.visible = !it.visible; applyTransform(it); save(it); renderList(); }));
    bt.append(btn('↕ وارونه', () => { it.flip = !it.flip; applyTransform(it); save(it); }));
    if (it.kind === 'video' || it.kind === 'audio') {
      bt.append(btn('⏯ پخش/توقف', () => { if (!it.media) return; if (it.media.paused) { it.paused = false; it.media.play(); } else { it.paused = true; it.media.pause(); } }));
      if (it.kind === 'video') bt.append(btn(it.muted === false ? '🔇 بی‌صدا' : '🔊 صدا', () => { it.muted = it.muted === false; if (it.media) it.media.muted = it.muted; save(it); renderList(); }));
    }
    bt.append(btn('↺ بازنشانی', () => { Object.assign(it, { scale: 1, rot: 0, tilt: 0, lift: 0, dx: 0, dy: 0, flip: false, spin: 0 }); applyTransform(it); save(it); renderList(); }));
    bt.append(btn('🗑 حذف', () => removeItem(it), 'ghost small danger'));
    el.append(head, ctr, bt); list.append(el);
  }
}

$('fileInput').onchange = (e) => { addFiles([...e.target.files]); e.target.value = ''; };
$('addText').onclick = () => { const t = prompt('متن:', 'سلام AR'); if (t) addItem({ kind: 'note', name: 'text', text: t, color: '#ffe14d' }); };
$('addCube').onclick = () => addItem({ kind: 'cube', name: 'Cube', color: '#19c3ff', spin: 0.6 });
$('addSphere').onclick = () => addItem({ kind: 'sphere', name: 'Sphere', color: '#ff5f8f' });
$('addArrow').onclick = () => addItem({ kind: 'arrow', name: 'Arrow', color: '#2bd67b' });

const stage = $('stage'), drop = $('drop');
let dragDepth = 0;
stage.addEventListener('dragenter', (e) => { e.preventDefault(); dragDepth++; drop.classList.add('on'); });
stage.addEventListener('dragleave', () => { if (--dragDepth <= 0) { dragDepth = 0; drop.classList.remove('on'); } });
stage.addEventListener('dragover', (e) => e.preventDefault());
stage.addEventListener('drop', (e) => { e.preventDefault(); dragDepth = 0; drop.classList.remove('on'); addFiles([...e.dataTransfer.files]); });
document.addEventListener('paste', (e) => { const f = [...(e.clipboardData?.files || [])]; if (f.length) addFiles(f); });

// ---------------------------------------------------------------- markers, snapshot, fullscreen
const dict = new AR.Dictionary(DICT);
function markerSvg(id) { return dict.generateSVG(id); }
function download(blob, name) { const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 2000); }
async function svgToPng(svg, size = 1000) {
  const img = new Image(); img.src = 'data:image/svg+xml;base64,' + btoa(svg); await img.decode();
  const c = document.createElement('canvas'), pad = size / 8; c.width = c.height = size + pad * 2;
  const x = c.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, c.width, c.height); x.imageSmoothingEnabled = false; x.drawImage(img, pad, pad, size, size);
  return new Promise((r) => c.toBlob(r, 'image/png'));
}
$('btnMarkers').onclick = () => {
  const g = $('markerGrid'); g.replaceChildren();
  for (let i = 0; i < MARKERS; i++) {
    const cell = document.createElement('div'); cell.className = 'marker-cell';
    const svg = markerSvg(i); cell.innerHTML = svg;
    const t = document.createElement('b'); t.textContent = `مارکر #${i}`;
    cell.append(t, btn('⬇ ذخیره PNG', async () => download(await svgToPng(svg), `marker-${i}.png`), 'small'));
    g.append(cell);
  }
  $('markersDlg').showModal();
};
$('closeMarkers').onclick = () => $('markersDlg').close();
$('btnShot').onclick = () => {
  const c = document.createElement('canvas'); c.width = videoCanvas.width; c.height = videoCanvas.height;
  const x = c.getContext('2d'); x.drawImage(videoCanvas, 0, 0); x.drawImage(glCanvas, 0, 0, c.width, c.height);
  c.toBlob((b) => download(b, `ar-${Date.now()}.png`), 'image/png');
};
$('btnFull').onclick = () => document.fullscreenElement ? document.exitFullscreen() : stage.requestFullscreen();

// ---------------------------------------------------------------- start
for (const rec of (await idb('readonly', (s) => s.getAll())) || []) { const it = { ...rec }; items.push(it); await mount(it); }
items.sort((a, b) => a.created - b.created);
renderList();
refreshLink();
loop();
