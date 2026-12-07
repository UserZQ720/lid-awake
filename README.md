# 合盖活跃 Lid Awake

合盖活跃是 macOS 菜单栏工具。点菜单栏的笔记本图标，在「合盖时保持唤醒」处开启或关闭。只有系统确认已开启时，笔记本旁才显示绿点；菜单也会用文字显示实际状态。

## 电量保护

- 由外接电源供电时，不限制时长；电池充满、仍在用外接电源时也一样。
- 使用电池时，合盖活跃已开启且读到电量低于 30%，会尝试自动关闭，恢复由 macOS 管理的休眠。刚好 30% 不关闭。低于 30% 时也不能从菜单重新开启。
- 重新接电不会自动开启。如果无法读取电量，不猜测状态；如果系统拒绝自动关闭，菜单会提示手动关闭并检查权限。

## 安装和权限

使用 macOS、Python 3 和 Xcode 命令行工具（含 Swift 编译器），在项目目录运行 `python3 install.py`。安装程序会本地编译、签名，在当前账户下注册一个菜单栏登录项，不会自动开启合盖活跃，也不再向桌面添加开关。两个原开关由菜单调用，仍使用其原有的管理员授权流程。

首次手动使用开关时，如尚未授权，系统会弹出管理员提示。获准后，原版的免密规则仍仅允许当前账户执行两条固定的开启／关闭休眠命令。电量保护只以非交互模式调用其中的**关闭**命令：不申请新权限、不弹密码框、绝不自动开启。不建议一直关闭系统休眠；外出收进包前应手动确认已关闭。

如果已安装旧版，请先恢复系统休眠、退出旧状态程序，并备份旧桌面开关、旧状态程序和登录项。安装程序检测到冲突会退出，不覆盖用户原来的文件。

## 卸载

在菜单中关闭合盖活跃。停止并移除本工具的当前账户登录项，再移除应用数据和原版授予该账号的免密规则（如果存在）。关闭合盖活跃不等于撤掉免密规则。若卸载的是较早版本，还需移走当时安装在桌面的两个开关。

```sh
launchctl bootout "gui/$(id -u)/com.carbonj.lid-awake.status"
pkill -f 'Lid Awake/合盖活跃状态.app/Contents/MacOS/LidAwakeStatus'
rm "$HOME/Library/LaunchAgents/com.carbonj.lid-awake.status.plist"
rm -r "$HOME/Library/Application Support/Lid Awake"
sudo rm "/private/etc/sudoers.d/lid-awake-$(id -un)"
```

## 无安装验证

在 Mac 上构建到临时目录后，可运行不改变电源设置的自测。测试覆盖接电和充满、电池 31%／30%／29%／0%、读取失败、绿点和开关目标。

```sh
out="$(mktemp -d)"
python3 install.py --build "$out"
"$out/合盖活跃状态.app/Contents/MacOS/LidAwakeStatus" --self-test "$out"
```

本项目使用 [MIT License](LICENSE)。
