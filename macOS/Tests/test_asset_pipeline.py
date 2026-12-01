"""Path / transaction regressions use temporary copies, never the real library."""
import importlib.util
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('sync_assets', ROOT / 'scripts/sync_assets.py')
pipeline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pipeline)


class AssetPipelineTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='nook-asset-regression-')
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        for relative in (pipeline.LIBRARY, pipeline.ASSETS):
            shutil.copytree(ROOT / relative, self.root / relative)
        for relative in (pipeline.MAPPING, pipeline.INVENTORY, Path('Nook/Models/CharacterCatalog.swift'), Path('docs/assets/ASSET_DESCRIPTION_CHANGE_RECORD.md'), Path('docs/assets/MOVEMENT_RENDER_CALIBRATION.md')):
            destination = self.root / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / relative, destination)
        self.index = self.root / pipeline.LIBRARY / '索引.json'
        self.item = pipeline.read_json(self.index)['items'][0]
        self.destination = self.root / pipeline.ASSETS / (self.item['asset'] + '.imageset') / (self.item['asset'] + '.png')

    def change_index(self, edit):
        data = pipeline.read_json(self.index)
        edit(data)
        self.index.write_text(json.dumps(data, ensure_ascii=False), encoding='utf-8')

    def assert_rejected_without_publication(self):
        before = pipeline.tree_hashes(self.root / pipeline.ASSETS)
        with self.assertRaises(pipeline.ValidationError):
            pipeline.synchronize(self.root)
        self.assertEqual(before, pipeline.tree_hashes(self.root / pipeline.ASSETS))

    def test_relocated_root_has_no_workshop_dependency(self):
        plan = pipeline.validate(self.root)
        self.assertEqual(48, len(plan['copies']))
        self.assertEqual(45, plan['activePoses'])
        self.assertEqual([], plan['warnings'])
        for source, _, _ in plan['copies']:
            self.assertTrue(source.is_relative_to(self.root / pipeline.IMAGE_ROOT))
        self.assertFalse((self.root / 'character-materials/生产车间').exists())

    def test_repeat_sync_is_noop_and_keeps_fallback(self):
        before = pipeline.tree_hashes(self.root / pipeline.ASSETS)
        self.assertEqual(0, pipeline.synchronize(self.root)[1])
        self.assertEqual(0, pipeline.synchronize(self.root)[1])
        self.assertEqual(before, pipeline.tree_hashes(self.root / pipeline.ASSETS))

    def edit_mapping(self, edit):
        path = self.root / pipeline.MAPPING
        rows = pipeline.read_json(path)
        edit(rows)
        path.write_text(json.dumps(rows, ensure_ascii=False), encoding='utf-8')
        inventory_path = self.root / pipeline.INVENTORY
        inventory = pipeline.read_json(inventory_path)
        inventory['poses'] = rows
        inventory_path.write_text(json.dumps(inventory, ensure_ascii=False), encoding='utf-8')

    def test_retired_availability_must_match_index(self):
        self.edit_mapping(lambda rows: next(row for row in rows if row['sourceName']=='idle_03.png').update(runtimeEnabled=True))
        self.assert_rejected_without_publication()

    def test_retired_record_cannot_silently_return_to_catalog(self):
        path = self.root / 'Nook/Models/CharacterCatalog.swift'
        path.write_text(path.read_text()+'\nPetPose(id: "walk_front_01", imageName: "XiaoheiWalk03")\n')
        self.assert_rejected_without_publication()

    def test_override_current_value_must_match_metadata(self):
        self.edit_mapping(lambda rows: next(row for row in rows if row['sourceName']=='run_01.png').update(footBaseline=1))
        self.assert_rejected_without_publication()

    def test_override_does_not_hide_new_description_edits(self):
        path = self.root / pipeline.LIBRARY / '图片描述/run_01/描述.md'
        path.write_text(path.read_text().replace('- 姿态：airborne', '- 姿态：fallen'), encoding='utf-8')
        self.assertTrue(pipeline.validate(self.root)['warnings'])
        self.assert_rejected_without_publication()

    def test_override_requires_record_and_explanation(self):
        self.edit_mapping(lambda rows: next(row for row in rows if row['sourceName']=='run_01.png')['descriptionMetadataOverride'].update(reason=''))
        self.assert_rejected_without_publication()

    def test_retired_png_still_checked_and_preserved(self):
        item = next(item for item in pipeline.read_json(self.index)['items'] if item['name']=='walk_03.png')
        (self.root / item['productionSource']).write_bytes(b'broken archived source')
        self.assert_rejected_without_publication()

    def test_explicit_sync_repairs_stale_production_atomically(self):
        self.destination.write_bytes(b'stale test destination')
        with self.assertRaises(pipeline.ValidationError):
            pipeline.validate(self.root)
        self.assertEqual(1, pipeline.synchronize(self.root)[1])
        self.assertEqual(self.item['sha256'], pipeline.digest(self.destination))
        self.assertEqual(0, pipeline.synchronize(self.root)[1])

    def test_missing_official_png_rejects_all_updates(self):
        (self.root / self.item['productionSource']).unlink()
        self.assert_rejected_without_publication()

    def test_description_png_mismatch_rejects_all_updates(self):
        (self.root / pipeline.LIBRARY / self.item['descriptionImage']).write_bytes(b'mismatched test copy')
        self.assert_rejected_without_publication()

    def test_wrong_hash_rejects_all_updates(self):
        (self.root / self.item['productionSource']).write_bytes(b'tampered test source')
        self.assert_rejected_without_publication()

    def test_duplicate_pose_id_rejected(self):
        self.change_index(lambda data: data['items'][1].update(poseID=data['items'][0]['poseID']))
        self.assert_rejected_without_publication()

    def test_duplicate_asset_rejected(self):
        self.change_index(lambda data: data['items'][1].update(asset=data['items'][0]['asset']))
        self.assert_rejected_without_publication()

    def test_description_identity_conflict_rejected(self):
        path = self.root / pipeline.LIBRARY / self.item['description']
        path.write_text(path.read_text().replace(self.item['poseID'], 'different_pose'), encoding='utf-8')
        self.assert_rejected_without_publication()

    def test_semantic_description_conflict_is_reported_without_editing(self):
        path = self.root / pipeline.LIBRARY / self.item['description']
        text = path.read_text().replace('- 情绪：angry', '- 情绪：neutral')
        path.write_text(text, encoding='utf-8')
        conflicts = pipeline.validate(self.root)['warnings']
        self.assertEqual('情绪', conflicts[0]['field'])
        self.assertEqual(text, path.read_text())
        self.assert_rejected_without_publication()

    def test_chinese_annotations_preserve_technical_value(self):
        path = self.root / pipeline.LIBRARY / self.item['description']
        text = path.read_text().replace('- 尺寸宽：1024', '- 尺寸宽：1024（原登记尺寸）')
        path.write_text(text, encoding='utf-8')
        self.assertEqual([], pipeline.validate(self.root)['warnings'])
        self.assertEqual(0, pipeline.synchronize(self.root)[1])
        self.assertEqual(text, path.read_text())

    def test_visual_review_notes_are_handed_to_commander(self):
        path = self.root / pipeline.LIBRARY / self.item['description']
        path.write_text(path.read_text()+'\n- 待工程核对：测试登记方向与可见方向的差异。\n', encoding='utf-8')
        plan = pipeline.validate(self.root)
        self.assertTrue(any(note['name']==self.item['name'] and note['note']=='测试登记方向与可见方向的差异。' for note in plan['reviewNotes']))

    def test_old_source_cannot_be_current_entry(self):
        path = self.root / pipeline.MAPPING
        rows = pipeline.read_json(path)
        rows[0]['source'] = rows[0]['legacySource']
        path.write_text(json.dumps(rows), encoding='utf-8')
        # Keep inventory consistent so the current-source guard itself is exercised.
        inventory_path = self.root / pipeline.INVENTORY
        inventory = pipeline.read_json(inventory_path)
        inventory['poses'] = rows
        inventory_path.write_text(json.dumps(inventory), encoding='utf-8')
        self.assert_rejected_without_publication()

    def test_unsafe_asset_name_rejected(self):
        self.change_index(lambda data: data['items'][0].update(asset='../outside'))
        self.assert_rejected_without_publication()

    def test_failed_atomic_exchange_keeps_entire_old_catalog(self):
        self.destination.write_bytes(b'stale test destination')
        before = pipeline.tree_hashes(self.root / pipeline.ASSETS)
        with patch.object(pipeline, 'exchange_directories', side_effect=OSError('injected publication failure')):
            with self.assertRaises(OSError):
                pipeline.synchronize(self.root)
        self.assertEqual(before, pipeline.tree_hashes(self.root / pipeline.ASSETS))
        self.assertFalse(list((self.root / 'Nook').glob('.nook-assets-*')))

    def test_concurrent_edit_prevents_publication(self):
        self.destination.write_bytes(b'stale test destination')
        original_validate = pipeline.validate
        calls = 0

        def changed_validate(*args, **kwargs):
            nonlocal calls
            calls += 1
            if calls == 2:
                rows = pipeline.read_json(self.index)
                rows['registeredDate'] = 'concurrent edit'
                self.index.write_text(json.dumps(rows), encoding='utf-8')
            return original_validate(*args, **kwargs)

        before = pipeline.tree_hashes(self.root / pipeline.ASSETS)
        with patch.object(pipeline, 'validate', side_effect=changed_validate):
            with self.assertRaises(pipeline.ValidationError):
                pipeline.synchronize(self.root)
        self.assertEqual(before, pipeline.tree_hashes(self.root / pipeline.ASSETS))


if __name__ == '__main__':
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(AssetPipelineTests)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    if result.wasSuccessful():
        print(f'PASS asset path / sync regression: {result.testsRun} tests')
    raise SystemExit(0 if result.wasSuccessful() else 1)
