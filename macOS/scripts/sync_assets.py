#!/usr/bin/env python3
"""Validate the official static-pose library; explicitly publish its PNGs to Assets."""
import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile

LIBRARY = Path('character-materials/正式素材库')
IMAGE_ROOT = LIBRARY / '图片'
ASSETS = Path('Nook/Assets.xcassets')
MAPPING = Path('docs/assets/POSE_MAPPING.json')
INVENTORY = Path('docs/assets/MATERIAL_INVENTORY.json')


class ValidationError(Exception):
    pass


def require(condition, message):
    if not condition:
        raise ValidationError(message)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8'))


def safe_file(root, relative):
    path = Path(relative)
    require(not path.is_absolute() and '..' not in path.parts, f'Unsafe relative path: {relative}')
    target = root / path
    require(target.is_file() and not target.is_symlink(), f'Missing file or symlink: {relative}')
    require(not any((root / Path(*path.parts[:index])).is_symlink() for index in range(1, len(path.parts))), f'Path contains a symlink: {relative}')
    require(target.resolve().is_relative_to(root.resolve()), f'Path escapes root: {relative}')
    return target


def tree_hashes(path):
    require(path.is_dir() and not path.is_symlink(), f'Missing directory or symlink: {path}')
    result = {}
    for file in path.rglob('*'):
        require(not file.is_symlink(), f'Unexpected production symlink: {file}')
        if file.is_file():
            result[str(file.relative_to(path))] = digest(file)
    return result


def validate(root, check_production=True):
    library = root / LIBRARY
    index = read_json(library / '索引.json')
    items = index['items']
    rows = read_json(root / MAPPING)
    inventory = read_json(root / INVENTORY)
    require(len(items) == len(rows) == 48, 'Expected 48 official static poses and mappings')
    for field in ('name', 'poseID', 'asset'):
        values = [item[field] for item in items]
        require(len(set(values)) == len(values), f'Duplicate index {field}')
    require(len({row['poseID'] for row in rows}) == len(rows), 'Duplicate mapping poseID')
    require(len({row['asset'] for row in rows}) == len(rows), 'Duplicate mapping asset')
    require(inventory['poses'] == rows, 'Inventory poses disagree with current POSE_MAPPING')
    by_id = {row['poseID']: row for row in rows}
    for item in items:
        require(type(item.get('runtimeEnabled', True)) is bool, f'Invalid runtime availability: {item["name"]}')
    active_items = [item for item in items if item.get('runtimeEnabled', True)]
    require(inventory['runtimePoseCount'] == len(active_items), 'Runtime pose count disagrees with index')
    catalog = safe_file(root, 'Nook/Models/CharacterCatalog.swift').read_text(encoding='utf-8')
    catalog_matches = re.findall(r'PetPose\(\s*id:\s*"([^"]+)",\s*imageName:\s*"([^"]+)"', catalog)
    catalog_pairs = dict(catalog_matches)
    require(len(catalog_matches) == len(catalog_pairs) == len(active_items), 'Duplicate or unrecognized CharacterCatalog pose')
    require(catalog_pairs == {item['poseID']: item['asset'] for item in active_items}, 'CharacterCatalog ID / Asset mapping differs from active official index')
    require({p.name for p in (root / IMAGE_ROOT).glob('*.png')} == {item['name'] for item in items}, 'Official image directory has missing or unindexed PNGs')
    require({p.name for p in (library / '图片描述').iterdir() if p.is_dir()} == {Path(item['name']).stem for item in items}, 'Description folders differ from index')
    copies, fingerprints, warnings, differences, review_notes = [], {}, [], [], []
    for item in items:
        name, asset, pose = item['name'], item['asset'], item['poseID']
        require(re.fullmatch(r'[A-Za-z0-9_]+\.png', name) is not None, f'Invalid PNG name: {name}')
        require(re.fullmatch(r'[A-Za-z0-9_]+', asset) is not None, f'Invalid Asset: {asset}')
        source = str(IMAGE_ROOT / name)
        folder = Path(name).stem
        require(item['image'] == f'图片/{name}' and item['descriptionImage'] == f'图片描述/{folder}/{name}' and item['description'] == f'图片描述/{folder}/描述.md', f'Unexpected library paths for {name}')
        require(item['productionSource'] == source, f'Index productionSource mismatch: {name}')
        require(item['source'].startswith('character-materials/'), f'Missing historical source: {name}')
        require(item['originalSource'].startswith('character-materials/生产车间/'), f'Missing workshop provenance: {name}')
        row = by_id.get(pose)
        require(row is not None, f'Missing mapping: {pose}')
        require(type(row.get('runtimeEnabled', True)) is bool and row.get('runtimeEnabled', True) == item.get('runtimeEnabled', True), f'Runtime availability mismatch: {name}')
        if not item.get('runtimeEnabled', True):
            require(row.get('retirementDecision') == item.get('retirementDecision') and bool(item.get('retirementDecision')), f'Missing retirement decision: {name}')
            decision = item['retirementDecision']
            fingerprints[decision] = digest(safe_file(root, decision))
        require(row['asset'] == asset and row['sourceName'] == name and row['sha256'] == item['sha256'], f'Mapping identity / hash mismatch: {name}')
        require(row['source'] == source and row['sourceRelative'] == name, f'Mapping does not use official source: {name}')
        require(row['originalSource'] == item['originalSource'] and row['legacySource'] == item['source'], f'Provenance mismatch: {name}')
        require(row['description'] == str(LIBRARY / item['description']), f'Description mapping mismatch: {name}')
        for relative in (source, str(LIBRARY / item['descriptionImage'])):
            file = safe_file(root, relative)
            require(digest(file) == item['sha256'], f'Library PNG hash mismatch: {relative}')
            fingerprints[relative] = digest(file)
        description_path = str(LIBRARY / item['description'])
        description = safe_file(root, description_path).read_text(encoding='utf-8')
        fingerprints[description_path] = digest(root / description_path)
        fields = dict(re.findall(r'^- ([^：\n]+)：(.*)$', description, re.M))
        for note in re.findall(r'^- 待工程核对：(.*)$', description, re.M):
            review_notes.append({'name': name, 'note': note.strip()})
        for key, expected in [('Pose ID', pose), ('App Asset', asset), ('SHA-256', item['sha256'])]:
            require(fields.get(key, '').strip() == expected, f'Description identity / hash mismatch: {name} / {key}')
        metadata_fields = [('语义分类','primaryCategory'), ('姿态','posture'), ('运动方向','movementDirection'), ('原生朝向','nativeFacing'), ('情绪','emotion'), ('交互用途','interactionRole'), ('全身','isFullBody'), ('可镜像','allowMirroring'), ('尺寸宽','width'), ('尺寸高','height'), ('脚底基线','footBaseline'), ('显示缩放','scale')]
        override = row.get('descriptionMetadataOverride', {})
        previous_fields = override.get('fields', {})
        if override:
            require(bool(override.get('reason')) and bool(previous_fields), f'Unexplained metadata override: {name}')
            require(set(previous_fields) <= {field for _, field in metadata_fields}, f'Unknown metadata override field: {name}')
            decision = override['decisionRecord']
            fingerprints[decision] = digest(safe_file(root, decision))
            for field, values in previous_fields.items():
                require(values['current'] == row[field] and values['previous'] != values['current'], f'Stale metadata override: {name} / {field}')
        for key, field in metadata_fields:
            raw_value = fields.get(key, '').strip()
            # Art may annotate an unchanged technical token, e.g. sitting（坐姿登记）.
            actual = re.sub(r'\s*[（(].*$', '', raw_value).strip().strip('`')
            # Final art decisions can supersede historical technical registration.
            # Still validate the original token; never ignore later description edits.
            expected = str(previous_fields.get(field, {}).get('previous', row[field]))
            try:
                equal = float(actual) == float(expected)
            except ValueError:
                equal = actual.lower() == expected.lower()
            if not equal:
                warnings.append({'name': name, 'field': key, 'description': raw_value, 'metadata': expected})
        image_set = root / ASSETS / f'{asset}.imageset'
        require(image_set.is_dir() and not image_set.is_symlink(), f'Missing production Image Set: {asset}')
        contents = safe_file(root, str(ASSETS / f'{asset}.imageset/Contents.json'))
        filenames = [image['filename'] for image in read_json(contents)['images'] if 'filename' in image]
        require(filenames == [f'{asset}.png'], f'Unexpected production filename / scales: {asset}')
        destination = image_set / filenames[0]
        require(not destination.is_symlink(), f'Production PNG is a symlink: {asset}')
        require({p.name for p in image_set.glob('*.png')} <= {filenames[0]}, f'Unexpected extra PNG in {asset}')
        if not destination.is_file() or digest(destination) != item['sha256']:
            differences.append(asset)
        copies.append((root / source, destination, item['sha256']))
    require(not check_production or not differences, f'Production PNG hash mismatch / missing: {differences}')
    fallback = safe_file(root, str(ASSETS / 'Xiaohei.imageset/Xiaohei.png'))
    fingerprints[str(ASSETS / 'Xiaohei.imageset/Xiaohei.png')] = digest(fallback)
    for relative in (str(LIBRARY / '索引.json'), str(MAPPING), str(INVENTORY), 'Nook/Models/CharacterCatalog.swift'):
        fingerprints[relative] = digest(root / relative)
    return {'copies': copies, 'activePoses': len(active_items), 'fingerprints': fingerprints, 'warnings': warnings, 'differences': differences, 'reviewNotes': review_notes}


def exchange_directories(stage, target):
    # macOS provides an atomic directory exchange: readers see the whole old or new catalog.
    require(sys.platform == 'darwin', 'Atomic publication requires macOS renameatx_np')
    libc = ctypes.CDLL(None, use_errno=True)
    rename = libc.renameatx_np
    rename.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    rename.restype = ctypes.c_int
    if rename(-2, os.fsencode(stage), -2, os.fsencode(target), 2) != 0:
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error))


def synchronize(root):
    plan = validate(root, check_production=False)
    require(not plan['warnings'], f'Description metadata needs Commander review: {plan["warnings"]}')
    assets = root / ASSETS
    before = tree_hashes(assets)
    if not plan['differences']:
        return plan, 0
    with tempfile.TemporaryDirectory(prefix='.nook-assets-', dir=assets.parent) as temporary:
        stage = Path(temporary) / 'Assets.xcassets'
        shutil.copytree(assets, stage)
        for source, destination, expected in plan['copies']:
            staged = stage / destination.relative_to(assets)
            shutil.copyfile(source, staged)
            require(digest(staged) == expected, f'Staged PNG hash mismatch: {source}')
        staged_hashes = tree_hashes(stage)
        expected_tree = dict(before)
        for _, destination, expected in plan['copies']:
            expected_tree[str(destination.relative_to(assets))] = expected
        require(staged_hashes == expected_tree, 'Staging modified a non-pose resource')
        current = validate(root, check_production=False)
        require(not current['warnings'], 'Description metadata changed during synchronization')
        require(current['fingerprints'] == plan['fingerprints'] and tree_hashes(assets) == before, 'Files changed during synchronization; retry after edits finish')
        exchange_directories(stage, assets)
        # The old catalog is now in the staging location, removed by TemporaryDirectory.
    return plan, len(plan['differences'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--check', action='store_true', help='Read-only validation (default)')
    mode.add_argument('--sync', action='store_true', help='Explicit, atomic PNG publication after complete validation')
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parent.parent)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    try:
        root = args.root.resolve()
        if args.sync:
            plan, updated = synchronize(root)
        else:
            plan, updated = validate(root), 0
        result = {'result': 'passed', 'mode': 'sync' if args.sync else 'check', 'poses': len(plan['copies']), 'activePoses': plan['activePoses'], 'officialPNGCopies': len(plan['copies']) * 2, 'updatedAssets': updated, 'descriptionMetadataConflicts': plan['warnings'], 'descriptionReviewNotes': plan['reviewNotes']}
        if args.report:
            args.report.parent.mkdir(parents=True, exist_ok=True)
            args.report.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print(f"PASS official assets: {result['poses']} retained records, {result['activePoses']} runtime poses, {result['officialPNGCopies']} library PNG copies; {updated} updated Assets; {len(plan['warnings'])} description metadata conflicts; {len(plan['reviewNotes'])} art review notes")
        for warning in plan['warnings']:
            print('WARNING Commander review: ' + json.dumps(warning, ensure_ascii=False))
    except (ValidationError, OSError, ValueError, KeyError, TypeError) as error:
        print(f'FAIL official assets: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
