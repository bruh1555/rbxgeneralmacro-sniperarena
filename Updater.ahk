
#Requires AutoHotkey v2.0
#SingleInstance Force

repo := "bruh1555/rbxgeneralmacro-sniperarena"
branch := "main"
folder := A_ScriptDir
versionFile := folder "\.update-sha"
temp := A_Temp "\RBXMacroUpdater"
zip := temp "\update.zip"
extract := temp "\extract"
psFile := temp "\update.ps1"
mainPID := 0

if (A_Args.Length >= 1) {
    try mainPID := Integer(A_Args[1])
}

try {
    request := ComObject("WinHttp.WinHttpRequest.5.1")
    request.Open("GET", "https://api.github.com/repos/" repo "/commits/" branch, false)
    request.SetRequestHeader("User-Agent", "RBXMacro-Updater")
    request.Send()

    if (request.Status != 200)
        throw Error("GitHub returned HTTP " request.Status)

    if !RegExMatch(request.ResponseText, '"sha"\s*:\s*"([a-f0-9]{40})"', &match)
        throw Error("Could not read GitHub commit SHA.")

    remoteSHA := match[1]
} catch as err {
    MsgBox("UPDATE CHECK FAILED!`n`n" err.Message)
    ExitApp(0)
}

localSHA := FileExist(versionFile) ? Trim(FileRead(versionFile)) : ""

if (localSHA = remoteSHA)
    ExitApp(0)

if (mainPID && ProcessExist(mainPID)) {
    try {
        ProcessClose(mainPID)
        Loop 50 {
            if !ProcessExist(mainPID)
                break
            Sleep(100)
        }
        if ProcessExist(mainPID)
            throw Error("Could not close the running macro.")
    } catch as err {
        MsgBox("Could not close main.ahk:`n" err.Message)
        ExitApp(0)
    }
}

try {
    if DirExist(temp)
        DirDelete(temp, true)

    DirCreate(temp)
    Download("https://codeload.github.com/" repo "/zip/refs/heads/" branch, zip)

    if !FileExist(zip)
        throw Error("ZIP download failed.")

    DirCreate(extract)

    ps := Format(
        "$ErrorActionPreference = 'Stop'`n"
        "Expand-Archive -LiteralPath {1} -DestinationPath {2} -Force`n"
        "$source = {3}`n"
        "$target = {4}`n"
        "if (!(Test-Path $source)) {{ throw 'Repository folder not found' }}`n"
        "robocopy $source $target /MIR /R:2 /W:1 /XF Updater.ahk .update-sha`n"
        "if ($LASTEXITCODE -ge 8) {{ throw 'Robocopy failed' }}`n"
        "exit 0",
        PSQuote(zip),
        PSQuote(extract),
        PSQuote(extract "\rbxgeneralmacro-sniperarena-main"),
        PSQuote(folder)
    )

    FileAppend(ps, psFile, "UTF-8")

    powershell := A_WinDir "\System32\WindowsPowerShell\v1.0\powershell.exe"
    result := RunWait('"' powershell '" -NoProfile -ExecutionPolicy Bypass -File "' psFile '"', , "Hide")

    if (result != 0)
        throw Error("PowerShell update failed. Exit code: " result)

    if FileExist(versionFile)
        FileDelete(versionFile)

    FileAppend(remoteSHA, versionFile, "UTF-8")
    DirDelete(temp, true)

    if !FileExist(folder "\main.ahk")
        throw Error("main.ahk was not found after updating.")

    Run('"' folder '\main.ahk"')
    ExitApp(1)
} catch as err {
    if DirExist(temp)
        DirDelete(temp, true)

    MsgBox("UPDATE FAILED!`n`n" err.Message "`n`nYour macro was NOT restarted.")
    ExitApp(0)
}

PSQuote(value) {
    return "'" StrReplace(value, "'", "''") "'"
}
