#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""asset_chunks.py 单元测试（不依赖真实工程/网络）。

运行：python tools/test_asset_chunks.py
"""
import json
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_chunks as ac


def _write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    mode = "wb" if isinstance(data, bytes) else "w"
    with open(path, mode) as f:
        f.write(data)


class AssetChunksTest(unittest.TestCase):
    def setUp(self):
        self.proj = tempfile.mkdtemp(prefix="chunks_test_")
        self.out = os.path.join(self.proj, "_out")
        self.state = os.path.join(self.proj, "build", "pack_state.json")
        self.json = os.path.join(self.proj, "build", "chunks.json")
        p = lambda *a: os.path.join(self.proj, *a)
        # model asset: raw glb + png with import cache
        _write(p("assets", "models", "tower", "tower.glb"), b"GLB-RAW")
        _write(p("assets", "models", "tower", "tower.glb.import"),
               '[remap]\npath="res://.godot/imported/tower.glb-aaa.scn"\n[deps]\n'
               'dest_files=["res://.godot/imported/tower.glb-aaa.scn"]\n')
        _write(p(".godot", "imported", "tower.glb-aaa.scn"), b"SCENE-BYTES")
        _write(p("assets", "models", "tower", "tower.png"), b"PNG-RAW")
        _write(p("assets", "models", "tower", "tower.png.import"),
               '[deps]\ndest_files=["res://.godot/imported/tower.png-bbb.s3tc.ctex",'
               '"res://.godot/imported/tower.png-bbb.etc2.ctex"]\n')
        _write(p(".godot", "imported", "tower.png-bbb.s3tc.ctex"), b"S3TC")
        _write(p(".godot", "imported", "tower.png-bbb.etc2.ctex"), b"ETC2")
        _write(p(".godot", "imported", "tower.glb-aaa.md5"), b"MD5-IGNORED")
        _write(p("assets", "models", "tower", "info.json"), '{"name":"tower"}')
        _write(p("assets", "models", "tower", "README.md"), "docs")
        # audio skill asset (goes to hashed audio__skills_N chunk)
        _write(p("assets", "audio", "skills", "v4", "a.wav"), b"WAV-RAW")
        _write(p("assets", "audio", "skills", "v4", "a.wav.import"),
               '[deps]\ndest_files=["res://.godot/imported/a.wav-ccc.sample"]\n')
        _write(p(".godot", "imported", "a.wav-ccc.sample"), b"SAMPLE")
        _write(p("assets", "icon", "app.ico"), b"ICO-RAW")

    def tearDown(self):
        shutil.rmtree(self.proj, ignore_errors=True)

    def test_scan_groups_and_runtime_files(self):
        plan = {c["id"]: c for c in ac.scan(self.proj)}
        self.assertIn("models__tower", plan)
        self.assertIn("icon", plan)
        self.assertEqual(len([k for k in plan if k.startswith("audio__skills_")]), 1)
        files = set(plan["models__tower"]["files"])
        self.assertIn("assets/models/tower/tower.glb.import", files)
        self.assertIn(".godot/imported/tower.glb-aaa.scn", files)
        self.assertIn(".godot/imported/tower.png-bbb.s3tc.ctex", files)
        self.assertIn(".godot/imported/tower.png-bbb.etc2.ctex", files)
        self.assertIn("assets/models/tower/info.json", files)
        self.assertIn("assets/models/tower/README.md", files)
        # 原始 glb/png 不进包，与 Godot 导出素材包一致
        self.assertNotIn("assets/models/tower/tower.glb", files)
        self.assertNotIn("assets/models/tower/tower.png", files)
        # md5 是编辑器缓存，不进包
        self.assertFalse(any(f.endswith(".md5") for f in files))
        self.assertIn("assets/icon/app.ico", plan["icon"]["files"])

    def test_content_hash_changes_only_for_changed_chunk(self):
        before = {c["id"]: c["content_sha"] for c in ac.scan(self.proj)}
        _write(os.path.join(self.proj, ".godot", "imported", "tower.glb-aaa.scn"), b"SCENE-V2")
        after = {c["id"]: c["content_sha"] for c in ac.scan(self.proj)}
        self.assertNotEqual(before["models__tower"], after["models__tower"])
        self.assertEqual(before["icon"], after["icon"])
        audio_id = [k for k in before if k.startswith("audio__skills_")][0]
        self.assertEqual(before[audio_id], after[audio_id])

    def test_incremental_build_baseline_then_changed_chunk_only(self):
        common = ["--project", self.proj, "--out-dir", self.out, "--state", self.state,
                  "--out-json", self.json, "--gh-base", "https://gh.example/rel",
                  "--tag", "hotfix-t"]
        self.assertEqual(ac.main(["build", "--code", "10"] + common), 0)
        with open(self.json, encoding="utf-8") as f:
            data = json.load(f)
        self.assertTrue(all(i["code"] == 0 and not i["urls"] and i["size"] == 0 for i in data["items"]))
        self.assertEqual(os.listdir(self.out) if os.path.isdir(self.out) else [], [])
        with open(self.state, encoding="utf-8") as f:
            st0 = json.load(f)
        self.assertTrue(st0["chunks"]["items"])
        self.assertTrue(all(i["code"] == 0 and not i["urls"] for i in st0["chunks"]["items"]))

        _write(os.path.join(self.proj, ".godot", "imported", "tower.glb-aaa.scn"), b"SCENE-V2")
        self.assertEqual(ac.main(["build", "--code", "11"] + common), 0)
        with open(self.json, encoding="utf-8") as f:
            data = json.load(f)
        changed = [i for i in data["items"] if i["code"] == 11]
        self.assertEqual([i["id"] for i in changed], ["models__tower"])
        item = changed[0]
        self.assertEqual(item["pkg"], "EVE-chunk-models__tower-b11.pck")
        self.assertTrue(item["sha256"] and item["size"] > 0)
        self.assertEqual(item["urls"], ["https://xshy.top/update/pck/EVE-chunk-models__tower-b11.pck",
                                        "https://gh.example/rel/hotfix-t/EVE-chunk-models__tower-b11.pck"])
        pck = os.path.join(self.out, item["pkg"])
        entries = dict(ac.read_pck(pck))
        self.assertIn(".godot/imported/tower.glb-aaa.scn", entries)
        self.assertNotIn("assets/models/tower/tower.glb", entries)
        self.assertIn(".godot/imported/tower.png-bbb.s3tc.ctex", entries)
        # 其它分块保持基线 code=0，不带下载地址
        others = [i for i in data["items"] if i["id"] != "models__tower"]
        self.assertTrue(all(i["code"] == 0 and not i["urls"] for i in others))
        # 状态落盘
        with open(self.state, encoding="utf-8") as f:
            st = json.load(f)
        self.assertEqual(len(st["chunks"]["items"]), len(data["items"]))

        # 没改动再发：不重建、旧 code 保持
        self.assertEqual(ac.main(["build", "--code", "12"] + common), 0)
        with open(self.json, encoding="utf-8") as f:
            data2 = json.load(f)
        m = [i for i in data2["items"] if i["id"] == "models__tower"][0]
        self.assertEqual(m["code"], 11)
        self.assertEqual(m["pkg"], item["pkg"])
        self.assertEqual(len(os.listdir(self.out)), 1)

        # 改音效：只重建音效块
        _write(os.path.join(self.proj, ".godot", "imported", "a.wav-ccc.sample"), b"SAMPLE-V2")
        self.assertEqual(ac.main(["build", "--code", "13"] + common), 0)
        with open(self.json, encoding="utf-8") as f:
            data3 = json.load(f)
        changed3 = [i for i in data3["items"] if i["code"] == 13]
        self.assertEqual(len(changed3), 1)
        self.assertTrue(changed3[0]["id"].startswith("audio__skills_"))
        self.assertEqual(len(os.listdir(self.out)), 2)

    def test_missing_import_cache_refuses(self):
        os.remove(os.path.join(self.proj, ".godot", "imported", "tower.png-bbb.etc2.ctex"))
        with self.assertRaises(RuntimeError) as cm:
            ac.scan(self.proj)
        self.assertIn("导入缓存缺失", str(cm.exception))

    def test_safe_id_stability_for_large_groups(self):
        # 同一路径永远同块；新增文件不影响已有文件的块归属
        self.assertEqual(ac.chunk_for_asset("ships3d/foo.glb"), ac.chunk_for_asset("ships3d/foo.glb"))
        self.assertEqual(ac.chunk_for_asset("ships3d/foo.glb"), ac.chunk_for_asset("ships3d/foo_t1.png"))
        self.assertEqual(ac.chunk_for_asset("ships3d/foo.glb"), "ships3d__foo")
        self.assertEqual(ac.chunk_for_asset("models/amarr/x.glb"), "models__amarr")
        self.assertEqual(ac.chunk_for_asset("audio/ui/x.ogg"), "audio__ui")


if __name__ == "__main__":
    unittest.main(verbosity=2)
