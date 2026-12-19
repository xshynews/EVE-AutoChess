// 统一 Node CLI：提供 sof-assemble / sof-materials / black-dump / gr2-to-glb 批处理子命令。
// 复用 GrassRootAI/tools/space-assets 的严格解析器（零 C++/DLL）。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { resolveConfig, loadSpaceAssetsModules, openResourceIndex } from './_grassroot_loader.mjs';
import { exportGr2ToGlb, loadMasterSkeleton } from './gr2_to_glb.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));

function parseArgs(argv) {
  const cmd = argv[2];
  const opts = {};
  for (let i = 3; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const k = a.slice(2);
      const next = argv[i + 1];
      if (!next || next.startsWith('--')) opts[k] = true;
      else { opts[k] = next; i++; }
    }
  }
  return { cmd, opts };
}

function mergeSchemas(...schemas) {
  const out = {};
  for (const s of schemas) {
    for (const [k, v] of Object.entries(s)) {
      out[k] = Object.assign({}, out[k] || {}, v);
    }
  }
  return out;
}

function readJson(p) { return JSON.parse(fs.readFileSync(p, 'utf8')); }
function writeJson(p, obj) {
  fs.mkdirSync(path.dirname(p), { recursive: true });
  fs.writeFileSync(p, JSON.stringify(obj, null, 2), 'utf8');
}

function extractMaterialFromSofMatObj(doc, obj) {
  const props = doc.properties(obj) || {};
  const params = {};
  for (const ref of (props.parameters || [])) {
    const pp = doc.properties(ref) || {};
    if (pp.name) params[pp.name] = pp.value;
  }
  return {
    name: props.name || '',
    diffuse: params.DiffuseColor ? params.DiffuseColor.slice(0, 3) : null,
    fresnel: params.FresnelColor ? params.FresnelColor.slice(0, 3) : null,
    gloss: params.Gloss ? (Array.isArray(params.Gloss) ? params.Gloss[0] : params.Gloss) : null,
    dust: params.DustDiffuseColor ? params.DustDiffuseColor.slice(0, 3) : null,
    heat_glow: params.HeatGlowData || null,
  };
}

function dumpPaperdollBlack(doc, root) {
  const rp = doc.properties(root) || {};
  const meshes = [];
  const batches = [
    ['opaque', 'opaqueAreas'],
    ['decal', 'decalAreas'],
    ['transparent', 'transparentAreas'],
    ['additive', 'additiveAreas'],
    ['distortion', 'distortionAreas'],
  ];
  for (const mRef of (rp.meshes || [])) {
    const mp = doc.properties(mRef) || {};
    const areas = [];
    for (const [bName, field] of batches) {
      for (const aRef of (mp[field] || [])) {
        const ap = doc.properties(aRef) || {};
        const fx = ap.effect ? (doc.properties(ap.effect) || {}) : null;
        const params = {};
        const textures = {};
        if (fx) {
          for (const pr of (fx.parameters || [])) {
            try {
              const pp = doc.properties(pr) || {};
              if (pp.name && pp.value !== undefined) params[pp.name] = pp.value;
            } catch { /* skip unsupported curve/binding parameter */ }
          }
          for (const rr of (fx.resources || [])) {
            try {
              const ep = doc.properties(rr) || {};
              if (ep.name && ep.resourcePath) textures[ep.name] = ep.resourcePath;
            } catch { /* skip runtime texture */ }
          }
        }
        areas.push({
          batch: bName,
          name: ap.name || '',
          index: ap.index ?? 0,
          count: ap.count ?? 1,
          effect_name: fx?.name || '',
          effect_path: fx?.effectFilePath || '',
          params,
          textures,
        });
      }
    }
    meshes.push({
      name: mp.name || '',
      geometry_res_path: mp.geometryResPath || '',
      mesh_index: mp.meshIndex ?? 0,
      areas,
    });
  }
  return {
    type: root.type,
    name: rp.name || '',
    skeleton_name: rp.skeletonName || '',
    meshes,
  };
}

async function main() {
  const { cmd, opts } = parseArgs(process.argv);
  const cfg = resolveConfig(opts.grassroot || '', opts.assets || '');
  const mods = await loadSpaceAssetsModules(cfg.spaceAssets);
  const idx = openResourceIndex(mods.PreparationResourceIndex, cfg.assets);
  const sofSchema = readJson(path.join(cfg.spaceAssets, 'sof-black-schema.json'));
  const childSchema = readJson(path.join(cfg.spaceAssets, 'child-black-schema.json'));
  const pdSchema = readJson(path.join(HERE, 'paperdoll_black_schema.json'));

  if (cmd === 'sof-assemble') {
    const req = readJson(opts.in);
    const sofBytes = idx.read('res:/dx9/model/spaceobjectfactory/data.black', 256 * 1024 * 1024).bytes;
    const sofDoc = new mods.BlackDocument(sofBytes, sofSchema);
    const nativeSettings = { profile: 'NativeUnaugmentedSOFInitialSettings', alphaCutoutShadowsEnabled: false };

    // 按需缓存 hull decals 原始项（用于提取 position/rotation/scaling/textures/usage）
    const rootProps = sofDoc.properties(sofDoc.root);
    const hullByName = new Map();
    for (const hRef of (rootProps.hull || [])) {
      const nm = sofDoc.property(hRef, 'name');
      if (nm) hullByName.set(nm.toLowerCase(), hRef);
    }

    const extractHullDecals = (hullName) => {
      const hRef = hullByName.get((hullName || '').toLowerCase());
      if (!hRef) return [];
      const hp = sofDoc.properties(hRef);
      const out = [];
      for (const dsRef of (hp.hullDecals || hp.decalSets || [])) {
        const dsp = sofDoc.properties(dsRef);
        const items = [];
        for (const itRef of (dsp.items || [])) {
          const ip = sofDoc.properties(itRef);
          const textures = {};
          for (const tr of (ip.textures || [])) {
            const tp = sofDoc.properties(tr);
            if (tp?.name && tp?.resFilePath) textures[tp.name] = tp.resFilePath;
          }
          const params = {};
          for (const pr of (ip.parameters || [])) {
            const pp = sofDoc.properties(pr);
            if (pp?.name && pp?.value !== undefined) params[pp.name] = pp.value;
          }
          items.push({
            id: itRef.id,
            name: ip.name || '',
            usage: ip.usage ?? 0,
            logo_type: ip.logoType ?? 0,
            glow_color_type: ip.glowColorType ?? 0,
            position: ip.position || [0, 0, 0],
            rotation: ip.rotation || [0, 0, 0, 1],
            scaling: ip.scaling || [1, 1, 1],
            bone_index: ip.boneIndex ?? -1,
            textures,
            params,
          });
        }
        out.push({
          id: dsRef.id,
          name: dsp.name || '',
          visibility_group: dsp.visibilityGroup || '',
          items,
        });
      }
      return out;
    };

    const results = [];
    for (const item of req.items) {
      try {
        const m = mods.assembleBaseSOF(sofDoc, item.dna, (u) => idx.exists(u), nativeSettings);
        const slim = {
          id: item.id,
          dna: item.dna,
          ok: true,
          geometryURI: m.geometryURI,
          isSkinned: !!m.isSkinned,
          sof6: !!m.sof6,
          initialDirtLevel: m.initialDirtLevel ?? -0.5,
          boundingSphere: m.boundingSphere,
          shapeEllipsoidCenter: m.shapeEllipsoidCenter || [0, 0, 0],
          shapeEllipsoidRadius: m.shapeEllipsoidRadius || [1, 1, 1],
          areas: m.areas,
          customMasks: m.customMasks || [],
          inheritedColorSet: m.inheritedColorSet || null,
          decalConstruction: item.includeDecals ? (m.decalConstruction || null) : null,
          hullDecals: item.includeDecals ? extractHullDecals(item.dna.split(':')[0]) : [],
          boosterLocators: item.includeLocators ? (m.hullLocatorSets || []).filter((l) => /booster|vds_trail/i.test(l.name || '')) : [],
        };
        results.push(slim);
      } catch (e) {
        results.push({ id: item.id, dna: item.dna, ok: false, error: e.message });
      }
    }
    writeJson(opts.out, { results });
    return;
  }

  if (cmd === 'sof-materials') {
    const mats = {};
    // 1. data.black 内置 material 表
    const sofBytes = idx.read('res:/dx9/model/spaceobjectfactory/data.black', 256 * 1024 * 1024).bytes;
    const sofDoc = new mods.BlackDocument(sofBytes, sofSchema);
    const rp = sofDoc.properties(sofDoc.root);
    for (const mRef of (rp.material || [])) {
      const m = extractMaterialFromSofMatObj(sofDoc, mRef);
      if (m.name) mats[m.name.toLowerCase()] = m;
    }
    // 2. 独立 materials/*.black（SKINR 3P 材质）
    for (const uri of idx.entries.keys()) {
      if (uri.startsWith('res:/dx9/model/spaceobjectfactory/materials/') && uri.endsWith('.black')) {
        try {
          const b = idx.read(uri, 4 * 1024 * 1024).bytes;
          const d = new mods.BlackDocument(b, sofSchema);
          const m = extractMaterialFromSofMatObj(d, d.root);
          const key = (m.name || path.basename(uri, '.black')).toLowerCase();
          m.source_uri = uri;
          mats[key] = m;
        } catch { /* ignore malformed entry */ }
      }
    }
    writeJson(opts.out, { count: Object.keys(mats).length, materials: mats });
    return;
  }

  if (cmd === 'black-dump') {
    const req = readJson(opts.in);
    const schema = mergeSchemas(sofSchema, childSchema, pdSchema);
    const results = {};
    for (const uri of req.uris) {
      try {
        const b = idx.read(uri, 16 * 1024 * 1024).bytes;
        const d = new mods.BlackDocument(b, schema);
        results[uri] = { ok: true, data: dumpPaperdollBlack(d, d.root) };
      } catch (e) {
        results[uri] = { ok: false, error: e.message };
      }
    }
    writeJson(opts.out, { results });
    return;
  }

  if (cmd === 'gr2-to-glb') {
    const req = readJson(opts.in);
    const masterCache = new Map();
    const getMaster = (uri) => {
      if (!uri) return null;
      if (!masterCache.has(uri)) {
        const b = idx.read(uri, 64 * 1024 * 1024).bytes;
        masterCache.set(uri, loadMasterSkeleton(b, mods));
      }
      return masterCache.get(uri);
    };
    const results = [];
    for (const t of req.tasks) {
      try {
        const b = t.file ? fs.readFileSync(t.file) : idx.read(t.uri, 128 * 1024 * 1024).bytes;
        const masterBones = getMaster(t.master_skeleton_uri);
        const { glb, meta } = exportGr2ToGlb(b, mods, {
          mode: t.mode || 'ship',
          meshIndex: t.mesh_index ?? 0,
          meshIndices: t.mesh_indices || null,
          masterBones,
          skipFaceMorphs: t.skip_face_morphs === true,
        });
        fs.mkdirSync(path.dirname(t.out), { recursive: true });
        fs.writeFileSync(t.out, glb);
        results.push({ id: t.id || t.uri, ok: true, out: t.out, bytes: glb.length, meta });
      } catch (e) {
        results.push({ id: t.id || t.uri, ok: false, error: e.message });
      }
    }
    writeJson(opts.out, { results });
    return;
  }

  throw new Error(`Unknown command: ${cmd}`);
}

main().catch((e) => {
  console.error(e.stack || e.message);
  process.exit(1);
});
