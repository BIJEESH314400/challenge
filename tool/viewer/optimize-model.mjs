/**
 * Builds the mobile version of the ship model bundled in the app.
 *
 *   source:  assets/models/container-ship.glb        (supplied, 17.8 MB)
 *   output:  assets/models/container-ship-mobile.glb
 *
 * Used by the 3D viewer on phones with <= 3 GB RAM. The full model needs
 * ~440 MB of GPU memory for its textures (14 at 2048 px + 23 at 1024 px).
 *
 * What it does:
 *   - textures: the deck texture (Board_Mat, holds the yellow/black hazard
 *     stripes) stays at full resolution; every other texture is resized to
 *     at most 1024 px.
 *   - geometry: NOT simplified. An earlier version ran `simplify` with a 5%
 *     error budget, which on large meshes (the deck) moved surfaces enough
 *     to tear the hazard stripes, break the anchor chain and thin out the
 *     bulwark stays when zoomed in, for only ~2% fewer triangles.
 *   - meshopt compression (EXT_meshopt_compression) to keep the file small.
 *   - all 496 node names are kept, so part selection, groups and parts.json
 *     keep working.
 *
 * Run from tool/viewer:  npm run optimize-model
 */
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { meshopt } from '@gltf-transform/functions';
import { MeshoptDecoder, MeshoptEncoder } from 'meshoptimizer';
import sharp from 'sharp';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const SRC = path.join(root, 'assets/models/container-ship.glb');
const OUT = path.join(root, 'assets/models/container-ship-mobile.glb');
const MAX = 1024;
const KEEP_FULL_RES = new Set(['Board_Mat']); // materials whose textures stay sharp

await MeshoptDecoder.ready;
await MeshoptEncoder.ready;
const io = new NodeIO()
  .registerExtensions(ALL_EXTENSIONS)
  .registerDependencies({ 'meshopt.decoder': MeshoptDecoder, 'meshopt.encoder': MeshoptEncoder });

const doc = await io.read(SRC);

// Textures used by the materials that must stay sharp.
const keep = new Set();
for (const mat of doc.getRoot().listMaterials()) {
  if (!KEEP_FULL_RES.has(mat.getName())) continue;
  for (const t of [mat.getBaseColorTexture(), mat.getNormalTexture(),
    mat.getMetallicRoughnessTexture(), mat.getOcclusionTexture(), mat.getEmissiveTexture()]) {
    if (t) keep.add(t);
  }
}

let resized = 0;
for (const tex of doc.getRoot().listTextures()) {
  if (keep.has(tex)) continue;
  const image = tex.getImage();
  const meta = await sharp(image).metadata();
  if (Math.max(meta.width, meta.height) <= MAX) continue;
  const jpeg = tex.getMimeType() === 'image/jpeg';
  let pipeline = sharp(image).resize(MAX, MAX, { fit: 'inside' });
  pipeline = jpeg ? pipeline.jpeg({ quality: 88, mozjpeg: true }) : pipeline.png({ compressionLevel: 9 });
  tex.setImage(await pipeline.toBuffer());
  resized++;
}

await doc.transform(meshopt({ encoder: MeshoptEncoder, level: 'medium' }));
await io.write(OUT, doc);

const kb = (await import('node:fs')).statSync(OUT).size / 1024;
console.log(`Wrote ${OUT} (${(kb / 1024).toFixed(1)} MB): ${resized} textures resized to ${MAX}px, ` +
  `${keep.size} kept at full resolution, geometry unchanged.`);
