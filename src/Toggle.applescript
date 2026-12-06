on run
    set appPath to POSIX path of (path to me)
    set scriptPath to appPath & "Contents/Resources/toggle.sh"
    try
        set resultMessage to do shell script ("/bin/zsh " & quoted form of scriptPath)
    on error errorMessage
        display alert "无法更改合盖活跃设置" message errorMessage as warning buttons {"好"} default button "好"
        return
    end try
    try
        display notification resultMessage with title "合盖活跃"
    end try
end run
