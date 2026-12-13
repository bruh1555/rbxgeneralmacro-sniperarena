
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

; PID passed by main.ahk
mainPID := 0

if (A_Args.Length >= 1) {
    try mainPID := Integer(A_Args[1])
}

; =====================================
; CHECK GITHUB VERSION
; =====================================

try {
    request := ComObject("WinHttp.WinHttpRequest.5.1")
    request.Open(
        "GET",
        "https://api.github.com/repos/" repo "/commits/" branch,
        false
    )
    request.SetRequestHeader("User-Agent", "RBXMacro-Updater")
    request.Send()

    if (request.Status != 200)
        throw Error("GitHub API returned an error.")

    response := request.ResponseText

    if !RegExMatch(response, '"sha"\s*:\s*"([a-f0-9]{40})"', &match)
        throw Error("Couldn't read GitHub version.")

    remoteSHA := match[1]

} catch as err {
    MsgBox("Couldn't check for updates.`n" err.Message)
    ExitApp(0)
}

; =====================================
; COMPARE VERSIONS
; =====================================

localSHA := ""

if FileExist(versionFile)
    localSHA := Trim(FileRead(versionFile))

if (localSHA = remoteSHA)
    ExitApp(0)

; =====================================
; CLOSE RUNNING MACRO
; =====================================

if (mainPID && ProcessExist(mainPID)) {
    try ProcessClose(mainPID)

    while ProcessExist(mainPID)
        Sleep(100)
}

; =====================================
; DOWNLOAD UPDATE
; =====================================

try {
    if DirExist(temp)
        DirDelete(temp, true)

    DirCreate(temp)

    Download(
        "https://codeload.github.com/" repo "/zip/refs/heads/" branch,
        zip
    )

    DirCreate(extract)

    ; =================================
    ; EXTRACT AND REPLACE FILES
    ; =================================

    ps := "
    (
    $ErrorActionPreference = 'Stop'

    Expand-Archive -LiteralPath " PSQuote(zip) "
        -DestinationPath " PSQuote(extract) " -Force

    $source = " PSQuote(extract "\rbxgeneralmacro-sniperarena-main") "
    $target = " PSQuote(folder) "

    if (!(Test-Path $source)) {
        throw 'Repository folder not found.'
    }

    robocopy $source $target /MIR /R:2 /W:1 /XF Updater.ahk .update-sha

    if ($LASTEXITCODE -ge 8) {
        throw 'Failed to copy repository files.'
    }

    exit 0
    )"

    FileAppend(ps, psFile, "UTF-8")

    powershell := A_WinDir "\System32\WindowsPowerShell\v1.0\powershell.exe"

    result := RunWait(
        '"' powershell '" -NoProfile -ExecutionPolicy Bypass -File "' psFile '"',
        ,
        "Hide"
    )

    if (result != 0)
        throw Error("Failed to install update.")

    ; Save installed commit SHA
    if FileExist(versionFile)
        FileDelete(versionFile)

    FileAppend(remoteSHA, versionFile, "UTF-8")

    DirDelete(temp, true)

    ; =================================
    ; RESTART UPDATED MACRO
    ; =================================

    Run('"' folder '\main.ahk"')

    ExitApp(1)

} catch as err {
    if DirExist(temp)
        DirDelete(temp, true)

    MsgBox("Update failed!`n" err.Message)

    ; Try launching the macro again
    if FileExist(folder "\main.ahk")
        Run('"' folder '\main.ahk"')

    ExitApp(0)
}

PSQuote(value) {
    return "'" StrReplace(value, "'", "''") "'"
}
