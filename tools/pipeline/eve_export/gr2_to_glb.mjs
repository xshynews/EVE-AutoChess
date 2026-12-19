// 纯 Node.js GR2 -> glTF 2.0 (.glb) 导出器（复用 GrassRootAI 的 GR2 解析器，零 DLL）。
// 支持三种模式：
//   - ship:      导出静态船体网格（解包 quadv5 球面 TBN、float16 UV、按 PrimaryTopology.Groups 分面）
//   - character: 导出蒙皮人物/服装网格（UV0/UV1、重映射至主骨架的 JOINTS_0/WEIGHTS_0、可选 MorphTargets）
//   - skeleton:  仅导出主骨架层级（masterSkeletonFemale/Male）
import fs from 'node:fs';
import path from 'node:path';

function f16ToF32(h) {
  const s = (h >>> 15) & 1;
  const e = (h >>> 10) & 0x1f;
  const m = h & 0x3ff;
  if (e === 0) {
    if (m === 0) return s ? -0.0 : 0.0;
    return (s ? -1 : 1) * Math.pow(2, -14) * (m / 1024);
  }
  if (e === 31) return m === 0 ? (s ? -Infinity : Infinity) : NaN;
  return (s ? -1 : 1) * Math.pow(2, e - 15) * (1 + m / 1024);
}

function readScalar(buf, off, type, normalized) {
  switch (type) {
    case 10: return buf.readFloatLE(off);
    case 21: return f16ToF32(buf.readUInt16LE(off));
    case 11: case 13: {
      const v = buf.readInt8(off);
      return normalized ? Math.max(-1, v / 127) : v;
    }
    case 12: case 14: {
      const v = buf.readUInt8(off);
      return normalized ? v / 255 : v;
    }
    case 15: case 17: {
      const v = buf.readInt16LE(off);
      return normalized ? Math.max(-1, v / 32767) : v;
    }
    case 16: case 18: {
      const v = buf.readUInt16LE(off);
      return normalized ? v / 65535 : v;
    }
    case 19: return buf.readInt32LE(off);
    case 20: return buf.readUInt32LE(off);
    default: throw new Error(`Unsupported GR2 vertex member type ${type}`);
  }
}

function scalarSize(type) {
  if (type === 10 || type === 19 || type === 20) return 4;
  if (type >= 11 && type <= 14) return 1;
  if ((type >= 15 && type <= 18) || type === 21) return 2;
  throw new Error(`Unsupported GR2 vertex scalar type ${type}`);
}

function normalize3(x, y, z, fx = 0, fy = 1, fz = 0) {
  const l = Math.hypot(x, y, z);
  if (l < 1e-8 || !Number.isFinite(l)) return [fx, fy, fz];
  return [x / l, y / l, z / l];
}

function cross3(ax, ay, az, bx, by, bz) {
  return [ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx];
}

// 精确复现 quadv5_ppt__VS:62-74 球面 TBN 解包
function decodeSphericalTbn(b0, b1, b2, b3) {
  const TAU = 6.283185307179586;
  const PI = 3.141592653589793;
  const ax = (b0 / 255) * TAU - PI;
  const ay = (b1 / 255) * TAU - PI;
  const az = (b2 / 255) * TAU - PI;
  const aw = (b3 / 255) * TAU - PI;
  const sy = Math.abs(Math.sin(ay));
  const sw = Math.abs(Math.sin(aw));
  const T = normalize3(sy * Math.cos(ax), sy * Math.sin(ax), Math.cos(ay), 1, 0, 0);
  const B = normalize3(sw * Math.cos(az), sw * Math.sin(az), Math.cos(aw), 0, 0, 1);
  const sign = (ay > 0 && aw > 0) ? 1 : -1;
  const c = cross3(T[0], T[1], T[2], B[0], B[1], B[2]);
  const N = normalize3(c[0] * sign, c[1] * sign, c[2] * sign, 0, 1, 0);
  // glTF/Godot 要求 B_godot = cross(N, T) * tangent.w，且 T 正交于 N
  const ndt = N[0] * T[0] + N[1] * T[1] + N[2] * T[2];
  let To = [T[0] - N[0] * ndt, T[1] - N[1] * ndt, T[2] - N[2] * ndt];
  if (Math.hypot(To[0], To[1], To[2]) < 1e-6) {
    To = Math.abs(N[0]) < 0.9 ? cross3(1, 0, 0, N[0], N[1], N[2]) : cross3(0, 1, 0, N[0], N[1], N[2]);
  }
  To = normalize3(To[0], To[1], To[2], 1, 0, 0);
  const nt = cross3(N[0], N[1], N[2], To[0], To[1], To[2]);
  const w = (nt[0] * B[0] + nt[1] * B[1] + nt[2] * B[2]) >= 0 ? 1.0 : -1.0;
  return { N, T: [To[0], To[1], To[2], w] };
}

function makeTangentVec4(N, T, B) {
  const ndt = N[0] * T[0] + N[1] * T[1] + N[2] * T[2];
  let To = [T[0] - N[0] * ndt, T[1] - N[1] * ndt, T[2] - N[2] * ndt];
  if (Math.hypot(To[0], To[1], To[2]) < 1e-6) {
    To = Math.abs(N[0]) < 0.9 ? cross3(1, 0, 0, N[0], N[1], N[2]) : cross3(0, 1, 0, N[0], N[1], N[2]);
  }
  To = normalize3(To[0], To[1], To[2], 1, 0, 0);
  const nt = cross3(N[0], N[1], N[2], To[0], To[1], To[2]);
  const w = (nt[0] * B[0] + nt[1] * B[1] + nt[2] * B[2]) >= 0 ? 1.0 : -1.0;
  return [To[0], To[1], To[2], w];
}

class BinBuilder {
  constructor() {
    this.chunks = [];
    this.byteLength = 0;
    this.bufferViews = [];
    this.accessors = [];
  }
  pad4() {
    const rem = this.byteLength & 3;
    if (rem) {
      this.chunks.push(Buffer.alloc(4 - rem));
      this.byteLength += 4 - rem;
    }
  }
  addBufferView(typedOrBuf, target = undefined) {
    this.pad4();
    const buf = Buffer.isBuffer(typedOrBuf)
      ? typedOrBuf
      : Buffer.from(typedOrBuf.buffer, typedOrBuf.byteOffset, typedOrBuf.byteLength);
    const idx = this.bufferViews.length;
    const bv = { buffer: 0, byteOffset: this.byteLength, byteLength: buf.length };
    if (target !== undefined) bv.target = target;
    this.bufferViews.push(bv);
    this.chunks.push(buf);
    this.byteLength += buf.length;
    return idx;
  }
  addAccessor(typedOrBuf, componentType, type, count, target = undefined, minMax = null) {
    const bv = this.addBufferView(typedOrBuf, target);
    const acc = { bufferView: bv, componentType, count, type };
    if (minMax) {
      acc.min = minMax.min;
      acc.max = minMax.max;
    }
    const idx = this.accessors.length;
    this.accessors.push(acc);
    return idx;
  }
  finish() {
    this.pad4();
    return Buffer.concat(this.chunks, this.byteLength);
  }
}

function packGlb(gltf, bin) {
  const jsonBuf0 = Buffer.from(JSON.stringify(gltf), 'utf8');
  const jsonPad = (4 - (jsonBuf0.length & 3)) & 3;
  const jsonBuf = jsonPad ? Buffer.concat([jsonBuf0, Buffer.alloc(jsonPad, 0x20)]) : jsonBuf0;
  const binPad = (4 - (bin.length & 3)) & 3;
  const binBuf = binPad ? Buffer.concat([bin, Buffer.alloc(binPad, 0)]) : bin;
  const total = 12 + 8 + jsonBuf.length + 8 + binBuf.length;
  const out = Buffer.alloc(total);
  out.writeUInt32LE(0x46546c67, 0); // glTF
  out.writeUInt32LE(2, 4);
  out.writeUInt32LE(total, 8);
  out.writeUInt32LE(jsonBuf.length, 12);
  out.writeUInt32LE(0x4e4f534a, 16); // JSON
  jsonBuf.copy(out, 20);
  const bOff = 20 + jsonBuf.length;
  out.writeUInt32LE(binBuf.length, bOff);
  out.writeUInt32LE(0x004e4942, bOff + 4); // BIN
  binBuf.copy(out, bOff + 8);
  return out;
}

function minMaxVec3(arr) {
  const mn = [Infinity, Infinity, Infinity];
  const mx = [-Infinity, -Infinity, -Infinity];
  for (let i = 0; i < arr.length; i += 3) {
    for (let k = 0; k < 3; k++) {
      const v = arr[i + k];
      if (v < mn[k]) mn[k] = v;
      if (v > mx[k]) mx[k] = v;
    }
  }
  if (!Number.isFinite(mn[0])) return { min: [0, 0, 0], max: [0, 0, 0] };
  return { min: mn, max: mx };
}

function extractIndices(topology) {
  const use32 = topology.Indices && topology.Indices.length > 0;
  const src = use32 ? topology.Indices : (topology.Indices16 || []);
  const out = new Uint32Array(src.length);
  for (let i = 0; i < src.length; i++) {
    const v = src[i];
    const n = typeof v === 'number' ? v : (v.Int32 ?? v.UInt16 ?? v.Int16 ?? 0);
    out[i] = use32 ? (n >>> 0) : (n & 0xffff);
  }
  return out;
}

function appendSkeletonNodes(bones, nodes, rootChildren) {
  const baseIdx = nodes.length;
  const joints = [];
  const nameToJoint = new Map();
  for (let i = 0; i < bones.length; i++) {
    const b = bones[i];
    const t = b.Transform || {};
    const node = { name: b.Name || `Bone_${i}` };
    if (t.position && (t.position[0] || t.position[1] || t.position[2])) {
      node.translation = [t.position[0], t.position[1], t.position[2]];
    }
    if (t.orientation) {
      let [qx, qy, qz, qw] = t.orientation;
      const l = Math.hypot(qx, qy, qz, qw);
      if (l > 1e-8) { qx /= l; qy /= l; qz /= l; qw /= l; } else { qx = 0; qy = 0; qz = 0; qw = 1; }
      if (Math.abs(qx) > 1e-7 || Math.abs(qy) > 1e-7 || Math.abs(qz) > 1e-7 || Math.abs(qw - 1) > 1e-7) {
        node.rotation = [qx, qy, qz, qw];
      }
    }
    if (t.scaleShear && t.scaleShear.length >= 9) {
      const sx = t.scaleShear[0], sy = t.scaleShear[4], sz = t.scaleShear[8];
      if (Math.abs(sx - 1) > 1e-5 || Math.abs(sy - 1) > 1e-5 || Math.abs(sz - 1) > 1e-5) {
        node.scale = [sx, sy, sz];
      }
    }
    nodes.push(node);
    joints.push(baseIdx + i);
    nameToJoint.set(node.name.toLowerCase(), i);
  }
  for (let i = 0; i < bones.length; i++) {
    const pi = bones[i].ParentIndex;
    if (typeof pi === 'number' && pi >= 0 && pi < bones.length && pi !== i) {
      const parent = nodes[baseIdx + pi];
      if (!parent.children) parent.children = [];
      parent.children.push(baseIdx + i);
    } else {
      rootChildren.push(baseIdx + i);
    }
  }
  return { joints, nameToJoint, rootJoint: joints[0] };
}

function buildInverseBindMatrices(bones, bb) {
  const ibm = new Float32Array(bones.length * 16);
  for (let i = 0; i < bones.length; i++) {
    const m = bones[i].InverseWorldTransform;
    if (m && m.length === 16) {
      // Granny 行向量矩阵（平移在 [12..14]）按行存储与 glTF 列向量矩阵按列存储字节同构
      for (let k = 0; k < 16; k++) ibm[i * 16 + k] = Number.isFinite(m[k]) ? m[k] : (k % 5 === 0 ? 1 : 0);
    } else {
      ibm[i * 16 + 0] = 1; ibm[i * 16 + 5] = 1; ibm[i * 16 + 10] = 1; ibm[i * 16 + 15] = 1;
    }
  }
  return bb.addAccessor(ibm, 5126, 'MAT4', bones.length);
}

function computeAttrMap(storage) {
  const m = new Map();
  for (const a of storage.attributes) m.set(a.name, a);
  return m;
}

export function loadMasterSkeleton(bytes, mods) {
  const raw = mods.readGr2Raw(new Uint8Array(bytes));
  const sk = raw.fileInfo.Skeletons?.[0];
  if (!sk) throw new Error('Master skeleton GR2 contains no skeleton');
  return sk.Bones;
}

export function exportGr2ToGlb(bytes, mods, options = {}) {
  const mode = options.mode || 'ship';
  const raw = mods.readGr2Raw(new Uint8Array(bytes));
  const f = raw.fileInfo;
  const secs = mods.originalGr2Sections(bytes);

  const bb = new BinBuilder();
  const nodes = [];
  const meshes = [];
  const materials = [];
  const skins = [];
  const rootChildren = [];
  const meta = { mode, meshes: [], boneCount: 0, boundsMin: [0, 0, 0], boundsMax: [0, 0, 0] };

  let gMin = [Infinity, Infinity, Infinity];
  let gMax = [-Infinity, -Infinity, -Infinity];
  const mergeBounds = (mm) => {
    for (let k = 0; k < 3; k++) {
      if (mm.min[k] < gMin[k]) gMin[k] = mm.min[k];
      if (mm.max[k] > gMax[k]) gMax[k] = mm.max[k];
    }
  };

  if (mode === 'skeleton') {
    const bones = f.Skeletons?.[0]?.Bones || [];
    appendSkeletonNodes(bones, nodes, rootChildren);
    meta.boneCount = bones.length;
    const bin = bb.finish();
    const gltf = {
      asset: { version: '2.0', generator: 'eve-autochess-gr2-to-glb' },
      scene: 0,
      scenes: [{ name: 'Skeleton', nodes: rootChildren }],
      nodes,
    };
    if (bin.length) {
      gltf.buffers = [{ byteLength: bin.length }];
      gltf.bufferViews = bb.bufferViews;
      gltf.accessors = bb.accessors;
    }
    return { glb: packGlb(gltf, bin), meta };
  }

  let skinIdx = undefined;
  let targetBones = null;
  let nameToJoint = null;
  if (mode === 'character') {
    targetBones = options.masterBones || f.Skeletons?.[0]?.Bones || null;
    if (targetBones && targetBones.length) {
      const skInfo = appendSkeletonNodes(targetBones, nodes, rootChildren);
      nameToJoint = skInfo.nameToJoint;
      const ibmAcc = buildInverseBindMatrices(targetBones, bb);
      skinIdx = skins.length;
      skins.push({
        name: 'MasterSkeleton',
        inverseBindMatrices: ibmAcc,
        joints: skInfo.joints,
        skeleton: skInfo.rootJoint,
      });
      meta.boneCount = targetBones.length;
    }
  } else if (f.Skeletons?.[0]?.Bones) {
    meta.boneCount = f.Skeletons[0].Bones.length;
  }

  const wantedMeshes = options.meshIndices
    ? options.meshIndices
    : (mode === 'ship' ? [options.meshIndex ?? 0] : f.Meshes.map((_, i) => i));

  for (const mi of wantedMeshes) {
    const gm = f.Meshes[mi];
    if (!gm) continue;
    const verts = gm.PrimaryVertexData?.Vertices;
    if (!verts || !verts.length) continue;
    const st = mods.originalVertexStorage(raw, verts, secs);
    const am = computeAttrMap(st);
    const posA = am.get('Position');
    if (!posA) continue;
    const vCount = verts.length;

    const pos = new Float32Array(vCount * 3);
    const norm = new Float32Array(vCount * 3);
    const tan = new Float32Array(vCount * 4);
    const uv0A = am.get('TextureCoordinates0');
    const uv1A = am.get('TextureCoordinates1');
    const uv0 = uv0A ? new Float32Array(vCount * 2) : null;
    const uv1 = uv1A ? new Float32Array(vCount * 2) : null;
    const normA = am.get('Normal');
    const tanA = am.get('Tangent');
    const binA = am.get('Binormal');
    const isPackedTbn = !normA && tanA && tanA.components === 4 && (tanA.originalMemberType === 12 || tanA.originalMemberType === 14);

    for (let i = 0; i < vCount; i++) {
      const base = i * st.stride;
      const px = readScalar(st.bytes, base + posA.byteOffset + 0, posA.originalMemberType, posA.normalized);
      const py = readScalar(st.bytes, base + posA.byteOffset + 4, posA.originalMemberType, posA.normalized);
      const pz = readScalar(st.bytes, base + posA.byteOffset + 8, posA.originalMemberType, posA.normalized);
      pos[i * 3 + 0] = px; pos[i * 3 + 1] = py; pos[i * 3 + 2] = pz;

      if (isPackedTbn) {
        const to = base + tanA.byteOffset;
        const { N, T } = decodeSphericalTbn(st.bytes[to], st.bytes[to + 1], st.bytes[to + 2], st.bytes[to + 3]);
        norm[i * 3 + 0] = N[0]; norm[i * 3 + 1] = N[1]; norm[i * 3 + 2] = N[2];
        tan[i * 4 + 0] = T[0]; tan[i * 4 + 1] = T[1]; tan[i * 4 + 2] = T[2]; tan[i * 4 + 3] = T[3];
      } else {
        let N = [0, 1, 0];
        if (normA) {
          const ns = scalarSize(normA.originalMemberType);
          const no = base + normA.byteOffset;
          N = normalize3(
            readScalar(st.bytes, no, normA.originalMemberType, normA.normalized),
            readScalar(st.bytes, no + ns, normA.originalMemberType, normA.normalized),
            readScalar(st.bytes, no + ns * 2, normA.originalMemberType, normA.normalized),
          );
        }
        norm[i * 3 + 0] = N[0]; norm[i * 3 + 1] = N[1]; norm[i * 3 + 2] = N[2];
        if (tanA && tanA.components >= 3) {
          const ts = scalarSize(tanA.originalMemberType);
          const to = base + tanA.byteOffset;
          const T = normalize3(
            readScalar(st.bytes, to, tanA.originalMemberType, tanA.normalized),
            readScalar(st.bytes, to + ts, tanA.originalMemberType, tanA.normalized),
            readScalar(st.bytes, to + ts * 2, tanA.originalMemberType, tanA.normalized),
            1, 0, 0,
          );
          let B;
          if (binA && binA.components >= 3) {
            const bs = scalarSize(binA.originalMemberType);
            const bo = base + binA.byteOffset;
            B = normalize3(
              readScalar(st.bytes, bo, binA.originalMemberType, binA.normalized),
              readScalar(st.bytes, bo + bs, binA.originalMemberType, binA.normalized),
              readScalar(st.bytes, bo + bs * 2, binA.originalMemberType, binA.normalized),
              0, 0, 1,
            );
          } else {
            B = cross3(N[0], N[1], N[2], T[0], T[1], T[2]);
          }
          const tv4 = makeTangentVec4(N, T, B);
          tan[i * 4 + 0] = tv4[0]; tan[i * 4 + 1] = tv4[1]; tan[i * 4 + 2] = tv4[2]; tan[i * 4 + 3] = tv4[3];
        } else {
          const fallbackT = Math.abs(N[0]) < 0.9 ? cross3(0, 1, 0, N[0], N[1], N[2]) : cross3(0, 0, 1, N[0], N[1], N[2]);
          const Tn = normalize3(fallbackT[0], fallbackT[1], fallbackT[2], 1, 0, 0);
          tan[i * 4 + 0] = Tn[0]; tan[i * 4 + 1] = Tn[1]; tan[i * 4 + 2] = Tn[2]; tan[i * 4 + 3] = 1.0;
        }
      }

      if (uv0 && uv0A) {
        const us = scalarSize(uv0A.originalMemberType);
        const uo = base + uv0A.byteOffset;
        uv0[i * 2 + 0] = readScalar(st.bytes, uo, uv0A.originalMemberType, uv0A.normalized);
        uv0[i * 2 + 1] = readScalar(st.bytes, uo + us, uv0A.originalMemberType, uv0A.normalized);
      }
      if (uv1 && uv1A) {
        const us = scalarSize(uv1A.originalMemberType);
        const uo = base + uv1A.byteOffset;
        uv1[i * 2 + 0] = readScalar(st.bytes, uo, uv1A.originalMemberType, uv1A.normalized);
        uv1[i * 2 + 1] = readScalar(st.bytes, uo + us, uv1A.originalMemberType, uv1A.normalized);
      }
    }

    const posMM = minMaxVec3(pos);
    mergeBounds(posMM);
    const attrs = {
      POSITION: bb.addAccessor(pos, 5126, 'VEC3', vCount, 34962, posMM),
      NORMAL: bb.addAccessor(norm, 5126, 'VEC3', vCount, 34962),
      TANGENT: bb.addAccessor(tan, 5126, 'VEC4', vCount, 34962),
    };
    if (uv0) attrs.TEXCOORD_0 = bb.addAccessor(uv0, 5126, 'VEC2', vCount, 34962);
    if (uv1) attrs.TEXCOORD_1 = bb.addAccessor(uv1, 5126, 'VEC2', vCount, 34962);

    // 人物模式：写入 JOINTS_0 / WEIGHTS_0（重映射到主骨架索引）
    let meshSkin = undefined;
    if (mode === 'character' && skinIdx !== undefined && nameToJoint) {
      const biA = am.get('BoneIndices');
      const bwA = am.get('BoneWeights');
      const bindings = gm.BoneBindings || [];
      const remap = bindings.map((b) => {
        const nm = (b.BoneName || '').toLowerCase();
        return nameToJoint.has(nm) ? nameToJoint.get(nm) : 0;
      });
      const joints = new Uint16Array(vCount * 4);
      const weights = new Float32Array(vCount * 4);
      for (let i = 0; i < vCount; i++) {
        const base = i * st.stride;
        let wSum = 0;
        for (let k = 0; k < 4; k++) {
          let bi = 0;
          if (biA && k < biA.components) {
            const rawBi = readScalar(st.bytes, base + biA.byteOffset + k * scalarSize(biA.originalMemberType), biA.originalMemberType, false);
            bi = (rawBi >= 0 && rawBi < remap.length) ? remap[rawBi] : 0;
          }
          let bw = (k === 0) ? 1.0 : 0.0;
          if (bwA && k < bwA.components) {
            bw = readScalar(st.bytes, base + bwA.byteOffset + k * scalarSize(bwA.originalMemberType), bwA.originalMemberType, true);
          }
          joints[i * 4 + k] = bi;
          weights[i * 4 + k] = bw;
          wSum += bw;
        }
        if (wSum > 1e-6) {
          for (let k = 0; k < 4; k++) weights[i * 4 + k] /= wSum;
        } else {
          joints[i * 4 + 0] = remap[0] ?? 0;
          weights[i * 4 + 0] = 1.0;
          weights[i * 4 + 1] = 0; weights[i * 4 + 2] = 0; weights[i * 4 + 3] = 0;
        }
      }
      attrs.JOINTS_0 = bb.addAccessor(joints, 5123, 'VEC4', vCount, 34962);
      attrs.WEIGHTS_0 = bb.addAccessor(weights, 5126, 'VEC4', vCount, 34962);
      meshSkin = skinIdx;
    }

    // MorphTargets（若存在）
    const targets = [];
    const targetNames = [];
    const skipFace = options.skipFaceMorphs === true;
    for (const mt of (gm.MorphTargets || [])) {
      const mName = mt.ScalarName || mt.Name || '';
      if (!mName) continue;
      if (skipFace && !/(tuck|drape|hair|pinch|hood|boot|waist|shape$)/i.test(mName)) continue;
      const mVerts = mt.VertexData?.Vertices;
      if (!mVerts || mVerts.length !== vCount) continue;
      const mst = mods.originalVertexStorage(raw, mVerts, secs);
      const mam = computeAttrMap(mst);
      const mPosA = mam.get('Position');
      if (!mPosA) continue;
      const isDelta = !!mt.DataIsDeltas;
      const dPos = new Float32Array(vCount * 3);
      for (let i = 0; i < vCount; i++) {
        const o = i * mst.stride + mPosA.byteOffset;
        const x = mst.bytes.readFloatLE(o), y = mst.bytes.readFloatLE(o + 4), z = mst.bytes.readFloatLE(o + 8);
        dPos[i * 3 + 0] = isDelta ? x : (x - pos[i * 3 + 0]);
        dPos[i * 3 + 1] = isDelta ? y : (y - pos[i * 3 + 1]);
        dPos[i * 3 + 2] = isDelta ? z : (z - pos[i * 3 + 2]);
      }
      const dMM = minMaxVec3(dPos);
      const tObj = { POSITION: bb.addAccessor(dPos, 5126, 'VEC3', vCount, 34962, dMM) };
      targets.push(tObj);
      targetNames.push(mName);
    }

    const allIdx = extractIndices(gm.PrimaryTopology);
    const groups = [...(gm.PrimaryTopology.Groups || [])];
    if (!groups.length && allIdx.length >= 3) {
      groups.push({ MaterialIndex: 0, TriFirst: 0, TriCount: Math.floor(allIdx.length / 3) });
    }
    const primitives = [];
    const surfaceMeta = [];
    for (let gi = 0; gi < groups.length; gi++) {
      const g = groups[gi];
      if (!g.TriCount) continue;
      const start = g.TriFirst * 3;
      const count = g.TriCount * 3;
      const slice = allIdx.slice(start, start + count);
      const maxI = slice.reduce((a, b) => (b > a ? b : a), 0);
      let idxAcc;
      if (maxI <= 65534) {
        idxAcc = bb.addAccessor(Uint16Array.from(slice), 5123, 'SCALAR', count, 34963);
      } else {
        idxAcc = bb.addAccessor(slice, 5125, 'SCALAR', count, 34963);
      }
      const matIdx = materials.length;
      const matName = `m${mi}_a${g.MaterialIndex}`;
      materials.push({
        name: matName,
        pbrMetallicRoughness: { baseColorFactor: [0.8, 0.8, 0.8, 1.0], metallicFactor: 0.0, roughnessFactor: 0.6 },
        extras: { meshIndex: mi, materialIndex: g.MaterialIndex, groupIndex: gi },
      });
      const prim = { attributes: attrs, indices: idxAcc, material: matIdx, mode: 4 };
      if (targets.length) prim.targets = targets;
      primitives.push(prim);
      surfaceMeta.push({ surfaceIndex: primitives.length - 1, materialIndex: g.MaterialIndex, groupIndex: gi, triCount: g.TriCount, materialName: matName });
    }
    if (!primitives.length) continue;

    const glMeshIdx = meshes.length;
    const glMesh = { name: gm.Name || `Mesh_${mi}`, primitives };
    if (targets.length) {
      glMesh.weights = targets.map(() => 0.0);
      glMesh.extras = { targetNames };
    }
    meshes.push(glMesh);

    const nodeIdx = nodes.length;
    const node = { name: gm.Name || `Mesh_${mi}`, mesh: glMeshIdx };
    if (meshSkin !== undefined) node.skin = meshSkin;
    nodes.push(node);
    rootChildren.push(nodeIdx);

    meta.meshes.push({
      sourceMeshIndex: mi,
      nodeName: node.name,
      vertexCount: vCount,
      hasUv0: !!uv0,
      hasUv1: !!uv1,
      packedTbn: !!isPackedTbn,
      surfaces: surfaceMeta,
      morphNames: targetNames,
    });
  }

  if (Number.isFinite(gMin[0])) {
    meta.boundsMin = gMin;
    meta.boundsMax = gMax;
  }

  const bin = bb.finish();
  const gltf = {
    asset: { version: '2.0', generator: 'eve-autochess-gr2-to-glb' },
    scene: 0,
    scenes: [{ name: 'Scene', nodes: rootChildren }],
    nodes,
    meshes,
    materials,
    buffers: [{ byteLength: bin.length }],
    bufferViews: bb.bufferViews,
    accessors: bb.accessors,
  };
  if (skins.length) gltf.skins = skins;
  return { glb: packGlb(gltf, bin), meta };
}
