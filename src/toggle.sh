#!/bin/zsh
set -eu

target=$(<"${0:h}/target")
case "$target" in
    0|1) ;;
    *) print -u2 '无效的设置值。'; exit 1 ;;
esac

if ! /usr/bin/sudo -k -n -- /usr/bin/pmset -a disablesleep "$target" 2>/dev/null; then
    account=$(/usr/bin/id -un)
    case "$account" in
        (*[!a-zA-Z0-9_-]*|'') print -u2 '当前账户名包含不支持的字符。'; exit 1 ;;
    esac
    installer=$(/bin/cat <<'ROOT_SCRIPT'
set -eu
account=$1
rule="/private/etc/sudoers.d/lid-awake-$account"
temp=$(/usr/bin/mktemp /private/etc/sudoers.d/.lid-awake.XXXXXXXX)
trap '/usr/bin/unlink "$temp"' EXIT
/usr/bin/printf '%s\n' "$account ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0" > "$temp"
/usr/sbin/chown root:wheel "$temp"
/bin/chmod 0440 "$temp"
/usr/sbin/visudo -c -f "$temp" >/dev/null
if [ -e "$rule" ] || [ -L "$rule" ]; then
    /usr/bin/cmp -s "$temp" "$rule"
else
    /bin/ln "$temp" "$rule"
    if ! /usr/sbin/visudo -c >/dev/null; then
        /usr/bin/unlink "$rule"
        exit 1
    fi
fi
ROOT_SCRIPT
    )
    /usr/bin/osascript - "$installer" "$account" <<'APPLESCRIPT'
on run argv
    set commandText to "/bin/sh -c " & quoted form of (item 1 of argv) & " sh " & quoted form of (item 2 of argv)
    do shell script commandText with prompt "首次设置需要管理员授权，以便之后免密开启和关闭合盖活跃。" with administrator privileges
end run
APPLESCRIPT
    /usr/bin/sudo -k -n -- /usr/bin/pmset -a disablesleep "$target"
fi

if ! /usr/bin/pmset -g | /usr/bin/awk -v value="$target" '$1 == "SleepDisabled" && $2 == value { found = 1 } END { exit !found }'; then
    print -u2 '未能确认系统设置，请重试。'
    exit 1
fi
if [[ "$target" == 1 ]]; then
    print '合盖活跃已开启'
else
    print '合盖活跃已关闭'
fi
