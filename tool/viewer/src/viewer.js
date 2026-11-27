/**
 * MarineInspect 3D viewer (runs inside a Flutter WebView).
 *
 * Built with esbuild into assets/web/viewer.js (one file, no network needed).
 *
 * Flutter -> JS:  window.viewer.select(members, label, category)
 *                 window.viewer.clearSelection()
 *                 window.viewer.resetView()
 *                 window.viewer.setBadges([{node, count}])
 * JS -> Flutter:  FlutterBridge.postMessage(JSON) with type:
 *                 progress {value, phase} | loaded {nodes, triangles}
 *                 partTapped {node} | emptyTapped | engineRoomTapped
 *                 fps {value} | error {message}
 *
 * The model URLs come from the page query:
 *   viewer.html?model=/models/full.glb&modelLow=/models/mobile.glb
 * Low-end phones (<= 3 GB RAM) load modelLow, everything else model.
 */
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import { MeshoptDecoder } from 'three/examples/jsm/libs/meshopt_decoder.module.js';

// ------------------------------------------------------------------ bridge
function send(type, data = {}) {
  const msg = JSON.stringify({ type, ...data });
  if (window.FlutterBridge) window.FlutterBridge.postMessage(msg);
  else console.log('[viewer]', msg); // when opened in a desktop browser
}

// ------------------------------------------------------------------ setup
const params = new URLSearchParams(location.search);
const SHOW_HOTSPOT = params.get('hotspot') !== '0';

// Quality: "low" on entry-level phones (e.g. 2 GB RAM, basic GPU), else
// "high". Auto-detected from device memory; ?quality=low|high overrides.
const QUALITY = params.get('quality') ||
  ((navigator.deviceMemory || 4) <= 3 ? 'low' : 'high');
const LOW = QUALITY === 'low';

// Two versions of the model: full quality (?model=) for normal and
// high-end phones, mobile-optimised (?modelLow=) for low-end phones.
const MODEL_URL = (LOW && params.get('modelLow')) ||
  params.get('model') || '/models/container-ship.glb';

const container = document.getElementById('scene');
const renderer = new THREE.WebGLRenderer({
  antialias: !LOW,                 // MSAA is expensive on basic GPUs
  alpha: true,                     // CSS gradient behind the ship
  powerPreference: 'high-performance',
});
renderer.setClearColor(0x000000, 0);
// Cap the pixel ratio: phones report 2-3x. 1.5x looks sharp and is far
// cheaper; on low-end phones 1x (2.25x fewer pixels to shade than 1.5x).
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, LOW ? 1 : 1.5));
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
container.appendChild(renderer.domElement);

const scene = new THREE.Scene();
scene.background = null; // see body background in viewer.html
const pmrem = new THREE.PMREMGenerator(renderer);
scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
scene.add(new THREE.HemisphereLight(0xdbeafe, 0x0b1620, 0.6));
const sun = new THREE.DirectionalLight(0xffffff, 1.2);
sun.position.set(1, 2, 1.5);
scene.add(sun);

const camera = new THREE.PerspectiveCamera(45, window.innerWidth / window.innerHeight, 1, 1e6);
const controls = new OrbitControls(camera, renderer.domElement);
controls.enableDamping = true;   // smooth orbit / pinch-zoom / two-finger pan
controls.dampingFactor = 0.08;
controls.screenSpacePanning = true;
controls.maxPolarAngle = Math.PI * 0.85;

// ------------------------------------------------------------------ render on demand
// Only draw when something changed (camera moved, animation running).
// Saves battery and keeps the frame rate high on big models.
let needsRender = true;
const requestRender = () => { needsRender = true; };
controls.addEventListener('change', requestRender);

// FPS is measured only across back-to-back rendered frames (while the user
// orbits or the camera animates); idle time is not counted because we
// deliberately don't render when nothing changes.
let lastFrame = 0;
let intervalSum = 0;
let intervalCount = 0;
let lastReport = 0;
function loop(now) {
  requestAnimationFrame(loop);
  const tweening = stepTween(now);
  const moving = controls.update();
  if (!needsRender && !tweening && !moving) return;
  needsRender = false;
  renderer.render(scene, camera);
  updateOverlays();

  if (lastFrame && now - lastFrame < 100) {
    intervalSum += now - lastFrame;
    intervalCount++;
  }
  lastFrame = now;
  if (intervalCount >= 30 && now - lastReport > 2000) {
    send('fps', { value: Math.round((1000 * intervalCount) / intervalSum) });
    intervalSum = 0;
    intervalCount = 0;
    lastReport = now;
  }
}
requestAnimationFrame(loop);

window.addEventListener('resize', () => {
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
  renderer.setSize(window.innerWidth, window.innerHeight);
  requestRender();
});

renderer.domElement.addEventListener('webglcontextlost', (e) => {
  e.preventDefault();
  send('error', { message: 'The 3D view was interrupted by the system. Please reopen it.' });
});

// ------------------------------------------------------------------ model
const meshesByName = new Map(); // node name -> Mesh
let modelRoot = null;
let homeView = null; // { position, target } for Reset view

const loader = new GLTFLoader();
loader.setMeshoptDecoder(MeshoptDecoder); // model uses EXT_meshopt_compression

loader.load(
  MODEL_URL,
  (gltf) => {
    send('progress', { value: 1, phase: 'preparing' });
    modelRoot = gltf.scene;
    scene.add(modelRoot);

    let triangles = 0;
    modelRoot.traverse((obj) => {
      if (!obj.isMesh) return;
      // A node with one primitive becomes a Mesh with the node's name;
      // with several primitives, a Group (named) holds unnamed meshes.
      const name = obj.name || (obj.parent && obj.parent.name) || '';
      obj.userData.partName = name;
      if (name) meshesByName.set(name, obj);
      // "Digital twin" look from the design: every part rendered in blue.
      obj.material = Array.isArray(obj.material)
        ? obj.material.map(twinOf)
        : twinOf(obj.material);
      obj.userData.originalMaterial = obj.material;
      const geo = obj.geometry;
      triangles += geo.index ? geo.index.count / 3 : geo.attributes.position.count / 3;
    });

    frameWholeModel();
    placeHotspot();
    requestRender();
    send('loaded', { nodes: meshesByName.size, triangles: Math.round(triangles), quality: QUALITY });
  },
  (xhr) => {
    if (xhr.lengthComputable) {
      send('progress', { value: xhr.loaded / xhr.total, phase: 'downloading' });
    }
  },
  (err) => send('error', { message: 'Could not load the 3D model: ' + (err && err.message ? err.message : err) }),
);

function frameWholeModel() {
  const box = new THREE.Box3().setFromObject(modelRoot);
  const size = box.getSize(new THREE.Vector3());
  const center = box.getCenter(new THREE.Vector3());
  const radius = size.length() / 2;

  camera.near = radius / 1000;
  camera.far = radius * 20;
  camera.updateProjectionMatrix();
  controls.minDistance = radius * 0.03;
  controls.maxDistance = radius * 4;

  // 3/4 view from the bow, slightly above: the bow at the lower left and
  // the superstructure at the upper right, filling the screen (as in the
  // design). Distance: closest one where all 8 box corners fit.
  const dir = new THREE.Vector3(1.0, 0.62, -0.62).normalize();
  homeView = { position: fitBox(box, dir, 1.3), target: center.clone() };
  camera.position.copy(homeView.position);
  controls.target.copy(homeView.target);
  controls.update();
}

/**
 * Camera position looking along -dir at the box centre, as close as possible
 * while every corner stays inside `margin` of the screen (works for any
 * aspect ratio, unlike a bounding-sphere fit).
 */
function fitBox(box, dir, margin) {
  const center = box.getCenter(new THREE.Vector3());
  const corners = [];
  for (const x of [box.min.x, box.max.x])
    for (const y of [box.min.y, box.max.y])
      for (const z of [box.min.z, box.max.z]) corners.push(new THREE.Vector3(x, y, z));

  const probe = camera.clone();
  const fits = (dist) => {
    probe.position.copy(center).addScaledVector(dir, dist);
    probe.lookAt(center);
    probe.updateMatrixWorld();
    return corners.every((c) => {
      const p = c.clone().project(probe);
      return p.z < 1 && Math.abs(p.x) <= margin && Math.abs(p.y) <= margin;
    });
  };
  let lo = box.getSize(new THREE.Vector3()).length() * 0.05;
  let hi = fitDistance(box.getSize(new THREE.Vector3()).length() / 2) * 2;
  for (let i = 0; i < 30; i++) {   // binary search
    const mid = (lo + hi) / 2;
    if (fits(mid)) hi = mid; else lo = mid;
  }
  return center.clone().addScaledVector(dir, hi);
}

function fitDistance(radius) {
  const vFov = THREE.MathUtils.degToRad(camera.fov);
  const hFov = 2 * Math.atan(Math.tan(vFov / 2) * camera.aspect);
  return radius / Math.sin(Math.min(vFov, hFov) / 2);
}

// ------------------------------------------------------------------ camera tween
let tween = null;
function flyTo(position, target, duration = 700) {
  tween = {
    fromPos: camera.position.clone(), toPos: position.clone(),
    fromTarget: controls.target.clone(), toTarget: target.clone(),
    start: performance.now(), duration,
  };
  requestRender();
}

function stepTween(now) {
  if (!tween) return false;
  const t = Math.min(1, (now - tween.start) / tween.duration);
  const k = t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; // easeInOutCubic
  camera.position.lerpVectors(tween.fromPos, tween.toPos, k);
  controls.target.lerpVectors(tween.fromTarget, tween.toTarget, k);
  if (t >= 1) tween = null;
  return true;
}

// ------------------------------------------------------------------ materials
// Three looks per part, all opaque (cheap on mobile GPUs):
//   twin  normal "digital twin" blue (texture detail kept as blue shading)
//   hi    selected: bright cyan glow
//   dim   other parts while something is selected: darker blue
// Many meshes share one material (all 68 red doors use one), so materials are
// never edited in place: variants are created once per material and cached,
// and selecting just swaps mesh.material.
const twins = new Map();    // supplied material -> twin
const variants = new Map(); // twin -> { hi, dim }

/**
 * Monochrome shader tweak: the texture's colour is replaced by its
 * brightness, then tinted with the material colour. So a yellow container
 * and a red one both become blue, but keep their panel/door detail.
 */
function monochrome(mat, base, gain) {
  mat.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader.replace(
      '#include <map_fragment>',
      `#ifdef USE_MAP
         vec4 texel = texture2D( map, vMapUv );
         float lum = dot( texel.rgb, vec3( 0.299, 0.587, 0.114 ) );
         diffuseColor.rgb *= ${base.toFixed(2)} + ${gain.toFixed(2)} * lum;
       #endif`,
    );
  };
  // Same shader for every material using this look -> compiled once.
  mat.customProgramCacheKey = () => `mono-${base}-${gain}`;
  return mat;
}

function twinOf(material) {
  let t = twins.get(material);
  if (!t) {
    t = material.clone();
    t.color = new THREE.Color(0x4a8cc4);      // navy-blue tint (design)
    monochrome(t, 0.28, 1.0);
    if (t.emissive) { t.emissive = new THREE.Color(0x0c2c48); t.emissiveIntensity = 1; }
    t.metalness = 0.15;
    t.roughness = 0.6;
    t.transparent = false;
    t.opacity = 1;
    twins.set(material, t);
  }
  return t;
}

function variantsFor(twin) {
  let v = variants.get(twin);
  if (!v) {
    const hi = monochrome(twin.clone(), 0.6, 0.8);  // clone() drops the shader hook
    hi.color = new THREE.Color(0xa5e8ff);
    if (hi.emissive) { hi.emissive = new THREE.Color(0x38bdf8); hi.emissiveIntensity = 1.1; }
    const dim = monochrome(twin.clone(), 0.35, 1.1);
    dim.color = new THREE.Color(0x24445e);
    if (dim.emissive) { dim.emissive = new THREE.Color(0x06121c); dim.emissiveIntensity = 1; }
    if (LOW) dim.map = null; // one less texture lookup on basic GPUs
    v = { hi, dim };
    variants.set(twin, v);
  }
  return v;
}

function applyMaterial(mesh, kind) {
  const orig = mesh.userData.originalMaterial;
  if (kind === 'original') { mesh.material = orig; return; }
  mesh.material = Array.isArray(orig)
    ? orig.map((m) => variantsFor(m)[kind])
    : variantsFor(orig)[kind];
}

let selection = null; // { members:Set, anchor:Vector3, label }

function select(members, label, category) {
  if (!modelRoot) return;
  const set = new Set(members);
  const box = new THREE.Box3();
  let found = 0;
  modelRoot.traverse((obj) => {
    if (!obj.isMesh) return;
    const isMember = set.has(obj.userData.partName);
    applyMaterial(obj, isMember ? 'hi' : 'dim');
    if (isMember) { box.expandByObject(obj); found++; }
  });
  if (!found) { clearSelection(); return; }

  const center = box.getCenter(new THREE.Vector3());
  const radius = Math.max(box.getSize(new THREE.Vector3()).length() / 2, 1);
  // Keep the current viewing direction, move in to frame the part.
  const dir = camera.position.clone().sub(controls.target).normalize();
  const dist = Math.max(fitDistance(radius) * 1.4, controls.minDistance * 2);
  flyTo(center.clone().add(dir.multiplyScalar(dist)), center);

  selection = {
    members: set,
    anchor: new THREE.Vector3(center.x, box.max.y, center.z),
    label: label || '',
  };
  labelEl.innerHTML = ICONS[iconFor(category)];
  const text = document.createElement('span');
  text.textContent = selection.label; // textContent: names can't inject HTML
  labelEl.appendChild(text);
  labelEl.style.display = selection.label ? 'flex' : 'none';
  requestRender();
}

function clearSelection() {
  if (!modelRoot) return;
  modelRoot.traverse((obj) => { if (obj.isMesh) applyMaterial(obj, 'original'); });
  selection = null;
  labelEl.style.display = 'none';
  requestRender();
}

function resetView() {
  clearSelection();
  if (homeView) flyTo(homeView.position, homeView.target, 800);
}

// ------------------------------------------------------------------ tap to select
// A "tap" is a short press that barely moved; anything else is orbit/pan/zoom.
const raycaster = new THREE.Raycaster();
let down = null;
renderer.domElement.addEventListener('pointerdown', (e) => {
  down = { x: e.clientX, y: e.clientY, t: performance.now(), multi: !e.isPrimary };
});
renderer.domElement.addEventListener('pointerup', (e) => {
  if (!down || !modelRoot || down.multi) { down = null; return; }
  const moved = Math.hypot(e.clientX - down.x, e.clientY - down.y);
  const quick = performance.now() - down.t < 350;
  down = null;
  if (moved > 8 || !quick) return;

  const ndc = new THREE.Vector2(
    (e.clientX / window.innerWidth) * 2 - 1,
    -(e.clientY / window.innerHeight) * 2 + 1,
  );
  raycaster.setFromCamera(ndc, camera);
  const hit = raycaster.intersectObject(modelRoot, true).find((h) => {
    // when something is selected, dimmed parts are still tappable
    return h.object.isMesh && h.object.userData.partName;
  });
  if (hit) send('partTapped', { node: hit.object.userData.partName });
  else send('emptyTapped');
});

// ------------------------------------------------------------------ HTML overlays
const labelEl = document.getElementById('label');
const hotspotEl = document.getElementById('hotspot');
const badgeLayer = document.getElementById('badges');
let hotspotAnchor = null;
let badges = []; // [{ anchor:Vector3, el }]

hotspotEl.addEventListener('click', () => send('engineRoomTapped'));

function placeHotspot() {
  if (!SHOW_HOTSPOT) return;
  // Engine room sits low in the hull near the stern (-X end), above the propeller.
  const hull = meshesByName.get('Ship_Body') || modelRoot;
  const box = new THREE.Box3().setFromObject(hull);
  const size = box.getSize(new THREE.Vector3());
  // Use the hull side that faces the starting camera.
  const sideZ = homeView && homeView.position.z < box.getCenter(new THREE.Vector3()).z
    ? box.min.z : box.max.z;
  // Near the stern at the waterline; the button hangs below this point.
  hotspotAnchor = new THREE.Vector3(box.min.x + size.x * 0.18, box.min.y + size.y * 0.25, sideZ);
  hotspotEl.innerHTML = ICONS.engineer + '<span>Engine Room</span>';
  hotspotEl.style.display = 'flex';
}

/** badges: [{ node, count }] - red open-findings counters over parts. */
function setBadges(list) {
  badgeLayer.innerHTML = '';
  badges = [];
  for (const { node, count } of list || []) {
    const mesh = meshesByName.get(node);
    if (!mesh || !count) continue;
    const box = new THREE.Box3().setFromObject(mesh);
    const el = document.createElement('div');
    el.className = 'badge';
    el.textContent = String(count);
    badgeLayer.appendChild(el);
    badges.push({ anchor: new THREE.Vector3((box.min.x + box.max.x) / 2, box.max.y, (box.min.z + box.max.z) / 2), el });
  }
  requestRender();
}

const tmp = new THREE.Vector3();
function placeAt(el, anchor, offsetY = 0, below = false) {
  tmp.copy(anchor).project(camera);
  const visible = tmp.z < 1 && Math.abs(tmp.x) < 1.2 && Math.abs(tmp.y) < 1.2;
  el.style.visibility = visible ? 'visible' : 'hidden';
  if (!visible) return;
  const x = (tmp.x * 0.5 + 0.5) * window.innerWidth;
  const y = (-tmp.y * 0.5 + 0.5) * window.innerHeight;
  el.style.transform = below
    ? `translate(-50%, 0) translate(${x}px, ${y + offsetY}px)`
    : `translate(-50%, -100%) translate(${x}px, ${y - offsetY}px)`;
}

function updateOverlays() {
  if (selection && selection.label) placeAt(labelEl, selection.anchor, 12);
  if (hotspotAnchor) placeAt(hotspotEl, hotspotAnchor, 16, true);
  for (const b of badges) placeAt(b.el, b.anchor, 4);
}

// ------------------------------------------------------------------ icons
// Small inline SVG icons for the floating label and hotspot.
const svg = (d) => `<svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="#38bdf8" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
const ICONS = {
  crane: svg('<path d="M4 21h9M8 21V4h12M8 4l3 3M18 4v5"/><path d="M16 9h4v3h-4z"/>'),
  container: svg('<rect x="3" y="7" width="18" height="11" rx="1"/><path d="M8 7v11M13 7v11M18 7v11"/>'),
  anchor: svg('<circle cx="12" cy="5" r="2"/><path d="M12 7v14M5 13a7 7 0 0 0 14 0M8 11h8"/>'),
  boat: svg('<path d="M3 15l2 5h14l2-5H3zM12 3v12M12 4l6 9H12"/>'),
  part: svg('<path d="M12 2l9 5v10l-9 5-9-5V7z"/><path d="M12 22V12M21 7l-9 5-9-5"/>'),
  engineer: svg('<circle cx="9" cy="7" r="3"/><path d="M3 20a6 6 0 0 1 12 0"/><circle cx="18" cy="15" r="2.2"/><path d="M18 11.8v1M18 17.2v1M21.2 15h-1M15.8 15h-1"/>'),
};
function iconFor(category) {
  const c = (category || '').toLowerCase();
  if (c.includes('cargo handling')) return 'crane';
  if (c.includes('container')) return 'container';
  if (c.includes('mooring') || c.includes('anchor')) return 'anchor';
  if (c.includes('life') || c.includes('hull')) return 'boat';
  return 'part';
}

// ------------------------------------------------------------------ public API
window.viewer = { select, clearSelection, resetView, setBadges };
send('bridgeReady');
