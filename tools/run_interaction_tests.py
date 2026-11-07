"""Native interaction gates in disposable projects, without historical cities/JOI.

Only shared code/materials/items/marker SVGs and fixed type preloads are copied.
Synthetic dialogue/action/shop/quest Resources are generated inside the temporary
project. This is the native-write boundary; cleanup is not the safety mechanism.
"""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from run_voxel_migration_tests import ROOT, copy_code, hashes

TESTS = ('test_quest_handover.gd', 'test_quest_purchase.gd', 'test_story_authoring.gd', 'test_quest_presentation.gd', 'test_dialogue_story_history.gd', 'test_talk_shop.gd', 'test_action_script.gd', 'test_interact_launch_rules.gd', 'test_quest_state.gd')


def prepare_project(destination):
    copy_code(destination)
    for folder in ('content/items', 'content/item_icons', 'content/game_start', 'materials', 'tools/fixtures', 'assets/world_markers'):
        shutil.copytree(ROOT / folder, destination / folder, dirs_exist_ok=True)
    for name in TESTS:
        shutil.copyfile(ROOT / 'tools' / name, destination / 'tools' / name)
    shutil.copytree(ROOT / "scenes/combat/arenas", destination / "scenes/combat/arenas")
    (destination / "prefabs/items").mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / "prefabs/items/shore_shell.tscn", destination / "prefabs/items/shore_shell.tscn")
    for name in ("shore_keeper.tscn", "shore_keeper_visual.tscn"):
        shutil.copyfile(ROOT / "prefabs/items" / name, destination / "prefabs/items" / name)
    # Presentation fixture uses the same native dialogue owner as the real game.
    dialogue = destination / 'content/dialogues/camera_story_exchange.tres'
    dialogue.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / 'content/dialogues/camera_story_exchange.tres', dialogue)
    for relative in ('content/quests/harbor_cargo.tres', 'content/action_scripts/harbor_cargo_story_trial.tres',
                     'content/action_scripts/harbor_cargo_complete.tres', 'content/dialogues/harbor_cargo_done.tres'):
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / relative, target)
    for folder in ('shops', 'quests', 'action_scripts', 'dialogues'):
        for source in [*(ROOT / 'content' / folder).glob('story_tea_*.tres'), *(ROOT / 'content' / folder).glob('story_shell_*.tres')]:
            target = destination / 'content' / folder / source.name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
    (destination / '.interaction-test-sandbox').write_text('synthetic native interaction fixtures only\n', encoding='utf-8')
    (destination / 'project.godot').write_text('''config_version=5
[application]
config/name="EmberInteractionTests"
config/use_custom_user_dir=true
config/custom_user_dir="ember-tests/interactions-disposable"
[autoload]
EmberExploreProgress="*res://scripts/ember_explore_state.gd"
[rendering]
renderer/rendering_method="gl_compatibility"
''', encoding='utf-8')
    # Native UIDs and image imports belong to this disposable project. A class
    # list alone cannot register Resource UIDs or import new shared textures.
    result = subprocess.run([str(ROOT / 'tools/godot/Godot_v4.7.2-stable_win64.exe'),
                             '--headless', '--editor', '--import', '--path', str(destination)],
                            capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=90)
    output = result.stdout + result.stderr
    if result.returncode or 'ERROR:' in output:
        raise RuntimeError('Disposable fixture import failed:\n' + output)


def run_gate(godot, test):
    with tempfile.TemporaryDirectory(prefix='ember-interaction-') as temporary:
        destination = Path(temporary).resolve()
        prepare_project(destination)
        frozen = {folder: hashes(destination / folder) for folder in ('content/items', 'content/item_icons', 'content/game_start', 'materials', 'assets/world_markers')}
        environment = os.environ.copy()
        environment['EMBER_INTERACTION_TEST_ROOT'] = destination.as_posix()
        result = subprocess.run([str(godot), '--headless', '--path', str(destination), '--script', 'res://tools/' + test],
                                env=environment, capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=120)
        output = result.stdout + result.stderr
        print(output, end='')
        for folder, before in frozen.items():
            after = hashes(destination / folder)
            if before != after:
                raise RuntimeError('gate changed copied shared inputs: ' + folder)
        if result.returncode or 'ERROR:' in output or 'FAIL' in output or 'PASS' not in result.stdout:
            raise RuntimeError(test + ' failed')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', type=Path, default=ROOT / 'tools/godot/Godot_v4.7.2-stable_win64.exe')
    parser.add_argument('--test', choices=TESTS)
    args = parser.parse_args()
    godot = args.godot.resolve()
    if godot.name.endswith('_console.exe'):
        godot = godot.with_name(godot.name.replace('_console.exe', '.exe'))
    for test in (args.test,) if args.test else TESTS:
        run_gate(godot, test)
    print('PASS independent interaction gates; historical content absent, shared inputs unchanged')


if __name__ == '__main__':
    main()
