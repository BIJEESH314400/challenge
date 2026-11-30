/**
 * Inspectra Marine viewer (runs inside a Flutter WebView).
 *
 * Built with esbuild into assets/web/viewer.js (one file, no network needed).
 *
 * Two scenes live in the same page: the ship and the engine room (a separate
 * GLB). Switching between them is a 3D transition (camera flies into the
 * hull hotspot, short fade, camera flies into the engine room), not a page
 * reload, and "Back to ship" restores the exact ship camera.
 *
 * Flutter -> JS:  window.viewer.select(members, label, category)
 *                 window.viewer.clearSelection()
 *                 window.viewer.resetView()
 *                 window.viewer.setBadgeNames({node: "Friendly name"})
 *                 window.viewer.setBadges([{node, count}])
 *                 window.viewer.setLabels([{members, label, category}])
 *                 window.viewer.enterEngineRoom(url?)
 *                 window.viewer.exitEngineRoom()
 * JS -> Flutter:  FlutterBridge.postMessage(JSON) with type:
 *                 progress {value, phase} | loaded {nodes, triangles, scene}
 *                 partTapped {node} | emptyTapped | engineRoomTapped
 *                 sceneChanged {scene: "ship"|"engineRoom"}
 *                 fps {value} | error {message}
 *
 * Page query:
 *   viewer.html?model=/models/full.glb&modelLow=/models/mobile.glb
 *              &engineRoom=/models/engine-room.glb&scene=ship|engineRoom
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

// Two versions of the ship: full quality (?model=) for normal and
// high-end phones, mobile-optimised (?modelLow=) for low-end phones.
const SHIP_URL = (LOW && params.get('modelLow')) ||
  params.get('model') || '/models/container-ship.glb';
let engineRoomUrl = params.get('engineRoom') || '/models/engine-room.glb';
// Older callers opened the engine room as ?model=engine-room.glb&hotspot=0.
const START_SCENE = params.get('scene') === 'engineRoom' ||
  (!SHOW_HOTSPOT && /engine-room/.test(params.get('model') || ''))
  ? 'engineRoom' : 'ship';
if (START_SCENE === 'engineRoom' && /engine-room/.test(params.get('model') || '')) {
  engineRoomUrl = params.get('model');
}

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

// ------------------------------------------------------------------ scenes
/**
 * A loaded GLB scene:
 * { name, root, meshes: Map<nodeName, Mesh>, box, radius, home: {position, target},
 *   saved: {position, target} | null, triangles }
 */
const scenes = {};
const loading = {};   // name -> Promise<scene record>
let active = null;    // the scene record on screen
let switching = false;

const loader = new GLTFLoader();
loader.setMeshoptDecoder(MeshoptDecoder); // ship uses EXT_meshopt_compression

// Starting camera direction per scene: 3/4 view from above.
// Ship: bow at the lower left, superstructure at the upper right (design).
const HOME_DIR = {
  ship: new THREE.Vector3(1.0, 0.62, -0.62),
  engineRoom: new THREE.Vector3(0.55, 0.75, 1.0),
};

function loadScene(name, reportProgress) {
  if (loading[name]) return loading[name];
  const url = name === 'ship' ? SHIP_URL : engineRoomUrl;
  loading[name] = new Promise((resolve, reject) => {
    loader.load(
      url,
      (gltf) => {
        if (reportProgress) send('progress', { value: 1, phase: 'preparing' });
        const root = gltf.scene;
        root.visible = false;
        scene.add(root);

        const meshes = new Map();
        let triangles = 0;
        root.traverse((obj) => {
          if (!obj.isMesh) return;
          // A node with one primitive becomes a Mesh with the node's name;
          // with several primitives, a Group (named) holds unnamed meshes.
          const nodeName = obj.name || (obj.parent && obj.parent.name) || '';
          obj.userData.partName = nodeName;
          if (nodeName && !meshes.has(nodeName)) meshes.set(nodeName, obj);
          // Keep the GLB's own colours and textures.
          obj.material = Array.isArray(obj.material)
            ? obj.material.map(twinOf)
            : twinOf(obj.material);
          obj.userData.originalMaterial = obj.material;
          const geo = obj.geometry;
          triangles += geo.index ? geo.index.count / 3 : geo.attributes.position.count / 3;
        });

        const box = new THREE.Box3().setFromObject(root);
        const rec = {
          name, root, meshes, box,
          radius: box.getSize(new THREE.Vector3()).length() / 2,
          home: null, saved: null,
          triangles: Math.round(triangles),
        };
        rec.home = homeViewFor(rec);
        scenes[name] = rec;
        resolve(rec);
      },
      (xhr) => {
        if (reportProgress && xhr.lengthComputable) {
          send('progress', { value: xhr.loaded / xhr.total, phase: 'downloading' });
        }
      },
      (err) => {
        delete loading[name];
        reject(err);
      },
    );
  });
  return loading[name];
}

/** Shows [rec] and hides the other scene; resets overlays for it. */
function activate(rec) {
  for (const s of Object.values(scenes)) s.root.visible = s === rec;
  active = rec;
  clearSelection();
  setBadges([]);
  setLabels([]);
  applyCameraLimits(rec);
  hotspotEl.style.display = rec.name === 'ship' && hotspotAnchor ? 'flex' : 'none';
  requestRender();
}

function applyCameraLimits(rec) {
  camera.near = rec.radius / 1000;
  camera.far = rec.radius * 20;
  camera.updateProjectionMatrix();
  controls.minDistance = rec.radius * 0.03;
  controls.maxDistance = rec.radius * 4;
}

function homeViewFor(rec) {
  const dir = HOME_DIR[rec.name].clone().normalize();
  return { position: fitBox(rec.box, dir, rec.name === 'ship' ? 1.3 : 0.95), target: rec.box.getCenter(new THREE.Vector3()) };
}

function jumpTo(view) {
  tween = null;
  camera.position.copy(view.position);
  controls.target.copy(view.target);
  controls.update();
  requestRender();
}

const errorText = (err) => (err && err.message ? err.message : String(err));

/**
 * Resolves once the active scene is really on screen. A loaded model is not
 * visible yet: the GPU still has to compile its shaders and upload its
 * textures, which takes seconds on slow phones. Doing that here, behind the
 * Flutter loading overlay ("Preparing 3D view"), means the controls and the
 * mic never appear over an empty view.
 */
const nextFrame = () => new Promise((r) => requestAnimationFrame(() => r()));
async function firstFrame() {
  try {
    if (renderer.compileAsync) await renderer.compileAsync(scene, camera);
  } catch (_) { /* fall back to compiling during the render below */ }
  await nextFrame();
  renderer.render(scene, camera); // compiles anything left, uploads textures
  updateOverlays();
  // One more frame so the picture has actually been shown.
  await nextFrame();
  await nextFrame();
}

// First scene: the app is told "loaded" only once it has been drawn.
loadScene(START_SCENE, true).then(
  async (rec) => {
    activate(rec);
    if (rec.name === 'ship') placeHotspot();
    jumpTo(rec.home);
    send('progress', { value: 1, phase: 'preparing' });
    try {
      await firstFrame();
    } catch (_) { /* never block "loaded": the render loop draws it anyway */ }
    requestRender();
    send('loaded', { nodes: rec.meshes.size, triangles: rec.triangles, quality: QUALITY, scene: rec.name });
    // Warm the engine room in the background so the hotspot opens
    // instantly, but only after the ship is on screen and has had a moment
    // to settle, so the two don't compete for the phone's CPU and GPU.
    if (rec.name === 'ship') {
      setTimeout(() => loadScene('engineRoom', false).catch(() => {}), 1500);
    }
  },
  (err) => send('error', { message: 'Could not load the 3D model: ' + errorText(err) }),
);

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
/** Animates the camera; resolves when it arrives (or is superseded). */
function flyTo(position, target, duration = 700) {
  if (tween) tween.done();
  return new Promise((resolve) => {
    tween = {
      fromPos: camera.position.clone(), toPos: position.clone(),
      fromTarget: controls.target.clone(), toTarget: target.clone(),
      start: performance.now(), duration, done: resolve,
    };
    requestRender();
  });
}

function stepTween(now) {
  if (!tween) return false;
  const t = Math.min(1, (now - tween.start) / tween.duration);
  const k = t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; // easeInOutCubic
  camera.position.lerpVectors(tween.fromPos, tween.toPos, k);
  controls.target.lerpVectors(tween.fromTarget, tween.toTarget, k);
  if (t >= 1) { const done = tween.done; tween = null; done(); }
  return true;
}

const saveView = () => ({ position: camera.position.clone(), target: controls.target.clone() });

// ------------------------------------------------------------------ fade
const fadeEl = document.getElementById('fade');
function fade(to, ms) {
  fadeEl.style.transitionDuration = ms + 'ms';
  fadeEl.style.opacity = String(to);
  return new Promise((r) => setTimeout(r, ms));
}

// ------------------------------------------------------------------ scene transitions
/** Camera spot just outside the hull hotspot, looking at it. */
function hotspotView(distanceScale) {
  const ship = scenes.ship;
  const anchor = hotspotAnchor || ship.box.getCenter(new THREE.Vector3());
  const side = Math.sign(anchor.z - ship.box.getCenter(new THREE.Vector3()).z) || 1;
  const dir = new THREE.Vector3(-0.35, 0.3, side).normalize();
  return {
    position: anchor.clone().addScaledVector(dir, ship.radius * distanceScale),
    target: anchor.clone(),
  };
}

/** Same direction as the scene's home view but further out (fly-in start). */
function approachView(rec, scale) {
  const offset = rec.home.position.clone().sub(rec.home.target).multiplyScalar(scale);
  return { position: rec.home.target.clone().add(offset), target: rec.home.target.clone() };
}

async function enterEngineRoom(url) {
  if (switching || !active || active.name === 'engineRoom') return;
  if (url && !scenes.engineRoom && !loading.engineRoom) engineRoomUrl = url;
  switching = true;
  try {
    const ship = active;
    ship.saved = saveView();                       // "Back to ship" returns here
    clearSelection();
    hotspotEl.style.display = 'none';
    const roomPromise = loadScene('engineRoom', false);
    const into = hotspotView(0.06);
    await flyTo(into.position, into.target, 900);  // dive at the hotspot
    await fade(1, 220);
    const room = await roomPromise;
    activate(room);
    const start = approachView(room, 1.9);
    jumpTo(start);
    fade(0, 380);
    await flyTo(room.home.position, room.home.target, 950);
    send('sceneChanged', { scene: 'engineRoom', nodes: room.meshes.size });
  } catch (err) {
    // Couldn't open the engine room: stay on the ship.
    if (scenes.ship) {
      activate(scenes.ship);
      jumpTo(scenes.ship.saved || scenes.ship.home);
    }
    await fade(0, 200);
    send('sceneChanged', { scene: 'ship' });
    send('sceneError', { message: 'Could not open the engine room: ' + errorText(err) });
  } finally {
    switching = false;
  }
}

async function exitEngineRoom() {
  if (switching || !active || active.name === 'ship') return;
  switching = true;
  try {
    const room = active;
    clearSelection();
    const out = approachView(room, 1.9);
    const shipPromise = loadScene('ship', !scenes.ship);
    await Promise.all([flyTo(out.position, out.target, 700), fade(1, 520)]);
    const ship = await shipPromise;
    if (!hotspotAnchor) placeHotspot();
    activate(ship);
    jumpTo(hotspotView(0.06));                     // come back out of the hotspot
    fade(0, 380);
    const back = ship.saved || ship.home;
    await flyTo(back.position, back.target, 1000); // restore the ship camera
    send('sceneChanged', { scene: 'ship', nodes: ship.meshes.size });
  } catch (err) {
    if (scenes.engineRoom) activate(scenes.engineRoom);
    await fade(0, 200);
    send('sceneChanged', { scene: 'engineRoom' });
    send('sceneError', { message: 'Could not load the ship: ' + errorText(err) });
  } finally {
    switching = false;
  }
}

// ------------------------------------------------------------------ materials
// Parts keep the GLB's own materials (its real colours and textures).
// Three looks per part:
//   original  the model's material, untouched
//   hi        selected: same colours plus a cyan glow
//   dim       other parts while something is selected: same colours, darker
// Many meshes share one material (all 68 red doors use one), so materials are
// never edited in place: variants are created once per material and cached,
// and selecting just swaps mesh.material.
const variants = new Map(); // original material -> { hi, dim }

/** The model's own material (kept as-is so colours match the GLB). */
function twinOf(material) {
  return material;
}

function variantsFor(original) {
  let v = variants.get(original);
  if (!v) {
    const hi = original.clone();
    if (hi.emissive) {
      hi.emissive = new THREE.Color(0x38bdf8);   // cyan glow over the real colours
      hi.emissiveIntensity = 0.3;
      hi.emissiveMap = null;
    }
    const dim = original.clone();
    if (dim.color) dim.color = dim.color.clone().multiplyScalar(0.3);
    if (dim.emissive) { dim.emissive = new THREE.Color(0x000000); dim.emissiveMap = null; }
    if (LOW) dim.map = null; // one less texture lookup on basic GPUs
    v = { hi, dim };
    variants.set(original, v);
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
  if (!active || switching) return;
  const set = new Set(members);
  const box = new THREE.Box3();
  let found = 0;
  active.root.traverse((obj) => {
    if (!obj.isMesh) return;
    const isMember = set.has(obj.userData.partName);
    applyMaterial(obj, isMember ? 'hi' : 'dim');
    if (isMember) { box.expandByObject(obj); found++; }
  });
  if (!found) { clearSelection(); return; }

  const center = box.getCenter(new THREE.Vector3());
  const radius = Math.max(box.getSize(new THREE.Vector3()).length() / 2, active.radius * 0.01);
  // Keep the current viewing direction, move in to frame the part; if
  // something else would hide it (a generator behind the main engine),
  // look from higher up instead.
  const dist = Math.max(fitDistance(radius) * 1.4, controls.minDistance * 2);
  const dir = clearViewDirection(box, center, dist, set,
    camera.position.clone().sub(controls.target).normalize());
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
  refreshTagVisibility();
  requestRender();
}

/**
 * A camera direction (unit vector from the part towards the camera) from
 * which the part is visible: the current one if nothing blocks it, else the
 * same compass direction tilted up step by step towards straight down.
 * "Visible" = clear lines of sight from the part's centre, bottom and both
 * ends to the camera (one ray from the centre can graze over an obstacle
 * that still hides most of the part).
 */
const occlusionRay = new THREE.Raycaster();
function clearViewDirection(box, center, dist, members, current) {
  const size = box.getSize(new THREE.Vector3());
  const samples = [
    center,
    new THREE.Vector3(center.x, box.min.y + size.y * 0.15, center.z),
    new THREE.Vector3(box.min.x + size.x * 0.15, center.y, center.z),
    new THREE.Vector3(box.max.x - size.x * 0.15, center.y, center.z),
    new THREE.Vector3(center.x, center.y, box.min.z + size.z * 0.15),
    new THREE.Vector3(center.x, center.y, box.max.z - size.z * 0.15),
  ];
  const flat = new THREE.Vector3(current.x, 0, current.z);
  if (flat.lengthSq() < 1e-6) flat.set(0, 0, 1);
  flat.normalize();
  const start = Math.asin(THREE.MathUtils.clamp(current.y, -1, 1));
  const candidates = [current.clone()];
  for (const deg of [45, 58, 70, 80, 88]) {
    const a = THREE.MathUtils.degToRad(deg);
    if (a <= start) continue;
    candidates.push(flat.clone().multiplyScalar(Math.cos(a)).add(new THREE.Vector3(0, Math.sin(a), 0)));
  }
  const toCam = new THREE.Vector3();
  for (const dir of candidates) {
    const camPos = center.clone().addScaledVector(dir, dist);
    const blocked = samples.some((p) => {
      toCam.copy(camPos).sub(p);
      occlusionRay.set(p, toCam.clone().normalize());
      occlusionRay.far = toCam.length();
      return occlusionRay.intersectObject(active.root, true).some((h) =>
        h.object.isMesh && h.object.visible && !members.has(h.object.userData.partName));
    });
    if (!blocked) return dir.clone();
  }
  return candidates[candidates.length - 1].clone();
}

function clearSelection() {
  if (active) active.root.traverse((obj) => { if (obj.isMesh) applyMaterial(obj, 'original'); });
  selection = null;
  labelEl.style.display = 'none';
  refreshTagVisibility();
  requestRender();
}

function resetView() {
  clearSelection();
  if (active && !switching) flyTo(active.home.position, active.home.target, 800);
}

// ------------------------------------------------------------------ tap to select
// A "tap" is a short press that barely moved; anything else is orbit/pan/zoom.
const raycaster = new THREE.Raycaster();
let down = null;
renderer.domElement.addEventListener('pointerdown', (e) => {
  down = { x: e.clientX, y: e.clientY, t: performance.now(), multi: !e.isPrimary };
});
renderer.domElement.addEventListener('pointerup', (e) => {
  if (!down || !active || switching || down.multi) { down = null; return; }
  const moved = Math.hypot(e.clientX - down.x, e.clientY - down.y);
  const quick = performance.now() - down.t < 350;
  down = null;
  if (moved > 8 || !quick) return;

  const ndc = new THREE.Vector2(
    (e.clientX / window.innerWidth) * 2 - 1,
    -(e.clientY / window.innerHeight) * 2 + 1,
  );
  raycaster.setFromCamera(ndc, camera);
  const hit = raycaster.intersectObject(active.root, true).find((h) => {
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
const tagLayer = document.getElementById('tags');
let hotspotAnchor = null;
let badges = []; // [{ anchor:Vector3, el }]
let tags = [];   // [{ anchor:Vector3, el, members:[] }]

hotspotEl.addEventListener('click', () => { if (!switching) send('engineRoomTapped'); });

function placeHotspot() {
  if (!SHOW_HOTSPOT || !scenes.ship) return;
  const ship = scenes.ship;
  // Engine room sits low in the hull near the stern (-X end), above the propeller.
  const hull = ship.meshes.get('Ship_Body') || ship.root;
  const box = new THREE.Box3().setFromObject(hull);
  const size = box.getSize(new THREE.Vector3());
  // Use the hull side that faces the starting camera.
  const sideZ = ship.home.position.z < box.getCenter(new THREE.Vector3()).z
    ? box.min.z : box.max.z;
  // Near the stern at the waterline; the button hangs below this point.
  hotspotAnchor = new THREE.Vector3(box.min.x + size.x * 0.18, box.min.y + size.y * 0.25, sideZ);
  hotspotEl.innerHTML = ICONS.engineer + '<span>Engine Room</span>';
  if (active === ship) hotspotEl.style.display = 'flex';
}

function boxOfMembers(members) {
  const box = new THREE.Box3();
  if (!active) return box;
  for (const m of members) {
    const mesh = active.meshes.get(m);
    if (mesh) box.expandByObject(mesh);
  }
  return box;
}

/** badges: [{ node, count }] - red open-findings counters over parts. */
/** Friendly part names for the badges: { nodeName: "Gantry Crane 1" }. */
let badgeNames = {};
function setBadgeNames(map) {
  badgeNames = map || {};
}

/**
 * Open-findings badges: [{ node, count }]. Each badge is a small pill
 * "Gantry Crane 1 · 1 open". They stay hidden in the overview and fade in
 * only after zooming in (see badgeIsNear), so the whole-ship view isn't
 * cluttered with unexplained numbers.
 */
function setBadges(list) {
  badgeLayer.innerHTML = '';
  badges = [];
  for (const { node, count } of list || []) {
    if (!active || !active.meshes.get(node) || !count) continue;
    const box = boxOfMembers([node]);
    const el = document.createElement('div');
    el.className = 'badge far';
    const name = badgeNames[node];
    if (name) {
      const n = document.createElement('span');
      n.className = 'bn';
      n.textContent = name;
      el.appendChild(n);
    }
    const c = document.createElement('span');
    c.className = 'bc';
    c.textContent = `${count} open`;
    el.appendChild(c);
    badgeLayer.appendChild(el);
    const centre = box.getCenter(new THREE.Vector3());
    badges.push({
      node,
      el,
      anchor: new THREE.Vector3(centre.x, box.max.y, centre.z),
    });
  }
  requestRender();
}

/**
 * Badges show only when zoomed in: the camera is at 80 % or less of the
 * starting (home) distance, e.g. after a pinch-zoom or selecting a part.
 * The selected part's own badge stays hidden: its name label and the info
 * sheet already show it.
 */
const BADGE_ZOOM = 0.8;
function badgeIsNear(b) {
  if (selection && selection.members.has(b.node)) return false;
  if (!active || !active.home) return false;
  const home = active.home.position.distanceTo(active.home.target);
  return camera.position.distanceTo(controls.target) <= home * BADGE_ZOOM;
}

/**
 * Floating name tags (engine room machines): [{ members, label, category }].
 * A tag is a 48dp-tall touch target; tapping it selects the part like a
 * tap on the 3D mesh.
 */
function setLabels(list) {
  tagLayer.innerHTML = '';
  tags = [];
  for (const item of list || []) {
    const members = (item.members || []).filter((m) => active && active.meshes.has(m));
    if (!members.length) continue;
    const box = boxOfMembers(members);
    const el = document.createElement('button');
    el.type = 'button';
    el.className = 'tag';
    const text = document.createElement('span');
    text.textContent = item.label || members[0];
    el.appendChild(text);
    el.addEventListener('click', (e) => {
      e.stopPropagation();
      if (!switching) send('partTapped', { node: members[0] });
    });
    tagLayer.appendChild(el);
    tags.push({ anchor: new THREE.Vector3((box.min.x + box.max.x) / 2, box.max.y, (box.min.z + box.max.z) / 2), el, members });
  }
  refreshTagVisibility();
  requestRender();
}

/** The selected part already has the big label; hide its small tag. */
function refreshTagVisibility() {
  for (const t of tags) {
    const selected = selection && t.members.some((m) => selection.members.has(m));
    t.el.classList.toggle('hidden', !!selected);
  }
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
  if (hotspotAnchor && active && active.name === 'ship') placeAt(hotspotEl, hotspotAnchor, 16, true);
  for (const b of badges) {
    b.el.classList.toggle('far', !badgeIsNear(b));
    placeAt(b.el, b.anchor, 4);
  }
  if (tags.length) placeTags();
}

const TAG_H = 24; // visible pill height (px)
/**
 * Places the machine tags without overlaps: tags nearest the bottom of the
 * screen keep their spot, and any tag that would collide with one already
 * placed (or with the selected part's label) is stacked above it.
 */
function placeTags() {
  const placed = [];
  if (selection && selection.label && labelEl.style.visibility !== 'hidden') {
    tmp.copy(selection.anchor).project(camera);
    placed.push({
      x: (tmp.x * 0.5 + 0.5) * window.innerWidth,
      y: (-tmp.y * 0.5 + 0.5) * window.innerHeight - 12,
      w: labelEl.offsetWidth || 120, h: labelEl.offsetHeight || 30,
    });
  }
  const items = [];
  for (const t of tags) {
    if (t.el.classList.contains('hidden')) continue;
    tmp.copy(t.anchor).project(camera);
    if (!(tmp.z < 1 && Math.abs(tmp.x) < 1.2 && Math.abs(tmp.y) < 1.2)) {
      t.el.style.visibility = 'hidden';
      continue;
    }
    items.push({ t, x: (tmp.x * 0.5 + 0.5) * window.innerWidth, y: (-tmp.y * 0.5 + 0.5) * window.innerHeight - 6 });
  }
  items.sort((a, b) => b.y - a.y);
  for (const it of items) {
    if (!it.t.w) it.t.w = it.t.el.firstChild.offsetWidth || 0;
    const w = it.t.w || 90;
    let y = it.y; // bottom edge of the pill
    for (let k = 0; k < tags.length; k++) {
      const hit = placed.find((r) => Math.abs(r.x - it.x) < (r.w + w) / 2 + 4 &&
        y > r.y - r.h - 2 && y - TAG_H < r.y + 2);
      if (!hit) break;
      y = hit.y - hit.h - 3;
    }
    placed.push({ x: it.x, y, w, h: TAG_H });
    it.t.el.style.visibility = 'visible';
    it.t.el.style.transform = `translate(-50%, -100%) translate(${it.x}px, ${y}px)`;
  }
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
  if (c.includes('engine')) return 'engineer';
  return 'part';
}

// ------------------------------------------------------------------ public API
window.viewer = {
  select, clearSelection, resetView, setBadges, setBadgeNames, setLabels,
  enterEngineRoom, exitEngineRoom,
  get scene() { return active ? active.name : null; },
};
send('bridgeReady');
