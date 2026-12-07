#!/usr/bin/env python3
"""Build and install the desktop switches and menu-bar status application."""
import argparse
import os
import plistlib
from pathlib import Path
import shutil
import subprocess
import tempfile

PROJECT = Path(__file__).resolve().parent
SOURCE = PROJECT / "src"
STATUS_NAME = "合盖活跃状态.app"
LABEL = "com.carbonj.lid-awake.status"


def run(*args):
    subprocess.run(args, check=True)


def write_plist(path, data):
    path.write_bytes(plistlib.dumps(data))


def build(destination):
    destination.mkdir(parents=True, exist_ok=True)
    for name, target, identifier in (
        ("合盖活跃", "1", "com.carbonj.lid-awake.enable"),
        ("关闭合盖活跃", "0", "com.carbonj.lid-awake.disable"),
    ):
        app = destination / (name + ".app")
        run("/usr/bin/osacompile", "-o", str(app), str(SOURCE / "Toggle.applescript"))
        resources = app / "Contents/Resources"
        shutil.copy2(SOURCE / "toggle.sh", resources / "toggle.sh")
        (resources / "target").write_text(target)
        info = app / "Contents/Info.plist"
        data = plistlib.loads(info.read_bytes())
        data.update(CFBundleIdentifier=identifier, CFBundleName=name,
                    CFBundleDisplayName=name, LSUIElement=True)
        write_plist(info, data)
        run("/usr/bin/codesign", "--force", "--sign", "-", str(app))

    status = destination / STATUS_NAME
    executable_dir = status / "Contents/MacOS"
    executable_dir.mkdir(parents=True)
    write_plist(status / "Contents/Info.plist", {
        "CFBundleExecutable": "LidAwakeStatus",
        "CFBundleIdentifier": LABEL,
        "CFBundleName": "合盖活跃状态",
        "CFBundlePackageType": "APPL",
        "CFBundleVersion": "1",
        "LSUIElement": True,
        "NSHighResolutionCapable": True,
    })
    run("/usr/bin/swiftc", str(SOURCE / "Status.swift"), "-o", str(executable_dir / "LidAwakeStatus"))
    run("/usr/bin/codesign", "--force", "--sign", "-", str(status))
    for app in destination.glob("*.app"):
        run("/usr/bin/codesign", "--verify", "--strict", str(app))


def install():
    desktop = Path.home() / "Desktop"
    support = Path.home() / "Library/Application Support/Lid Awake"
    helpers = support / "Switches"
    agent = Path.home() / "Library/LaunchAgents" / (LABEL + ".plist")
    switches = [helpers / "合盖活跃.app", helpers / "关闭合盖活跃.app"]
    legacy_switches = [desktop / app.name for app in switches]
    targets = switches + legacy_switches + [support / STATUS_NAME, agent]
    existing = [str(path) for path in targets if path.exists() or path.is_symlink()]
    if existing:
        raise SystemExit("以下路径已存在，请先备份或移走，再运行安装：\n" + "\n".join(existing))

    with tempfile.TemporaryDirectory(prefix="lid-awake-build-") as temporary:
        output = Path(temporary) / "build"
        build(output)
        helpers.mkdir(parents=True, exist_ok=True)
        agent.parent.mkdir(parents=True, exist_ok=True)
        for switch in switches:
            shutil.copytree(output / switch.name, switch)
        shutil.copytree(output / STATUS_NAME, support / STATUS_NAME)
        write_plist(agent, {
            "Label": LABEL,
            "ProgramArguments": ["/usr/bin/open", "-gj", str(support / STATUS_NAME)],
            "RunAtLoad": True,
        })
        run("/bin/launchctl", "bootstrap", f"gui/{os.getuid()}", str(agent))
    print("安装完成。点击菜单栏的笔记本图标，即可控制合盖活跃。")


def main():
    parser = argparse.ArgumentParser(description="构建并安装合盖活跃")
    parser.add_argument("--build", type=Path, help="仅构建到指定空目录，不安装")
    args = parser.parse_args()
    if args.build:
        if args.build.exists() and any(args.build.iterdir()):
            raise SystemExit("构建目录必须为空。")
        build(args.build)
        print(f"构建完成：{args.build}")
    else:
        install()


if __name__ == "__main__":
    main()
