# 合盖活跃 Lid Awake

合盖活跃是一套 macOS 桌面开关和菜单栏状态图标。想让 Mac 合盖后继续运行时，双击桌面的「合盖活跃」。需要恢复合盖休眠时，双击「关闭合盖活跃」。

![桌面开关使用示意图](docs/workflow.svg)

开启和关闭后，看看菜单栏小电脑右上角的圆点。**绿色表示已开启，红色表示已关闭**。点击图标还能看到文字状态。

![菜单栏绿点与红点示意图](docs/status.svg)

上方为使用示意图。状态图标每两秒读取一次系统设置，并在登录后自动启动。两个开关执行完毕后自动退出，无需保持终端窗口打开。

## 安装

需要 macOS、Python 3 和 Xcode 命令行工具（包括 Swift 编译器）。在项目目录运行：

```sh
python3 install.py
```

安装程序会编译应用，将两个开关放到桌面，并将状态程序和登录启动项放到当前用户的资源库中。若目标路径已有同名文件，安装会停止，避免覆盖原有内容。

首次使用桌面开关时，系统会请求管理员授权。完成后，当前账户可免密执行 `pmset -a disablesleep 1` 和 `pmset -a disablesleep 0`。授权规则保存在 `/private/etc/sudoers.d/lid-awake-<账户名>`。

## 使用与卸载

合盖活跃开启时，系统的 `SleepDisabled` 值为 1。关闭后恢复为 0。设置由 macOS 的 `pmset` 管理，菜单栏图标显示该系统设置。

卸载前，双击「关闭合盖活跃」，然后删除桌面上的两个应用。在终端执行以下命令，停止并删除状态程序与登录启动项：

```sh
launchctl bootout "gui/$(id -u)/com.carbonj.lid-awake.status"
pkill -f 'Lid Awake/合盖活跃状态.app/Contents/MacOS/LidAwakeStatus'
rm "$HOME/Library/LaunchAgents/com.carbonj.lid-awake.status.plist"
rm -r "$HOME/Library/Application Support/Lid Awake"
sudo rm "/private/etc/sudoers.d/lid-awake-$(id -un)"
```

## 构建检查

只构建到指定空目录，不安装：

```sh
python3 install.py --build /tmp/lid-awake-build
```

本项目使用 [MIT License](LICENSE)。
