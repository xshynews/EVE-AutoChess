// 动态解析 GrassRootAI/tools/space-assets 路径（禁止硬编码本机绝对路径）。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const REPO_ROOT = path.resolve(HERE, '..', '..', '..');

function loadLocalPaths() {
  const p = path.resolve(HERE, '..', 'paths.local.json');
  if (!fs.existsSync(p)) return {};
  try {
    return JSON.parse(fs.readFileSync(p, 'utf8'));
  } catch {
    return {};
  }
}

export function resolveConfig(cliGrassroot = '', cliAssets = '') {
  const local = loadLocalPaths();
  const grassroot = cliGrassroot || process.env.EVE_GRASSROOT_DIR || local.grassroot_dir || '';
  if (!grassroot || !fs.existsSync(path.join(grassroot, 'tools', 'space-assets'))) {
    throw new Error(
      '找不到 GrassRootAI/tools/space-assets：请设置 EVE_GRASSROOT_DIR、' +
      '在 tools/pipeline/paths.local.json 中填写 grassroot_dir，或传入 --grassroot。'
    );
  }
  const assets =
    cliAssets ||
    process.env.EVE_ASSETS_DIR ||
    local.eve_assets_dir ||
    path.join(grassroot, 'resource', 'eve-assets') ||
    local.client_dir ||
    '';
  if (!assets || !fs.existsSync(path.join(assets, 'ResFiles'))) {
    throw new Error(
      '找不到 EVE 原始资产目录（含 ResFiles/）：请设置 EVE_ASSETS_DIR 或 eve_assets_dir。'
    );
  }
  return { grassroot, assets, spaceAssets: path.join(grassroot, 'tools', 'space-assets') };
}

export async function loadSpaceAssetsModules(spaceAssetsDir) {
  const imp = (rel) => import(pathToFileURL(path.join(spaceAssetsDir, rel)).href);
  const [gr2Reader, gr2Storage, blackReader, sofAssemble, resIndex] = await Promise.all([
    imp('vendor/gr2/reader.js'),
    imp('gr2-vertex-storage.mjs'),
    imp('black-reader.mjs'),
    imp('sof-assemble.mjs'),
    imp('original-resource-index.mjs'),
  ]);
  return {
    readGr2Raw: gr2Reader.readGr2Raw,
    originalGr2Sections: gr2Storage.originalGr2Sections,
    originalVertexStorage: gr2Storage.originalVertexStorage,
    BlackDocument: blackReader.BlackDocument,
    assembleBaseSOF: sofAssemble.assembleBaseSOF,
    PreparationResourceIndex: resIndex.PreparationResourceIndex,
  };
}

export function openResourceIndex(PreparationResourceIndex, assetsRoot) {
  for (const sub of ['serenity', 'tq']) {
    const cands = [
      path.join(assetsRoot, sub, 'resfileindex_prefetch.txt'),
      path.join(assetsRoot, sub, 'resfileindex.txt'),
      path.join(assetsRoot, sub, 'resfileindex_Windows.txt'),
    ].filter((p) => fs.existsSync(p));
    if (cands.length) {
      return new PreparationResourceIndex(cands, path.join(assetsRoot, 'ResFiles'));
    }
  }
  throw new Error(`No resfileindex*.txt found under ${assetsRoot}`);
}
