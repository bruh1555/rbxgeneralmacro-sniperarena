#Requires AutoHotkey v2.0
#SingleInstance Force
#Include libs/JSON.ahk
#Include src/read.ahk
#Include src/updateoffsets.ahk
Persistent
if (A_PtrSize != 8) {
    MsgBox("This script requires 64-bit AutoHotkey v2 because Roblox is a 64-bit process.", "RBX General Macro - Sniper Arena")
    ExitApp()
}
updater := A_ScriptDir "\Updater.ahk"
if FileExist(updater) {
    currentPID := DllCall("GetCurrentProcessId", "UInt")
    updateResult := RunWait(
        '"' A_AhkPath '" "' updater '" ' currentPID,
        ,
        "Hide"
    )
    if (updateResult = 1)
        ExitApp()
}
Global LightMode := 0
Global AllowedPlaceIds := [126042865144779, 81864505280935, 115517196855730, 114302148100793, 97351083183660, 90165746516953]
Global CurrentPlaceId := 0
Global ReaderSetupError := ""
Global LastBlockedPlaceId := 0
Global BlockedPlaceReadCount := 0
Global PlaceCheckMessage := "waiting for Roblox"
try {
    InitializeOffsets(A_ScriptDir)
} catch as err {
    ReaderSetupError := "Offset setup failed: " . err.Message
}
try {
    LightMode := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme")
} catch {
    LightMode := 0
}
if (LightMode) {
    BgColor := "F2F2F2", CardColor := "FFFFFF", TextColor := "000000"
    BtnColor := "E0E0E0", AccentColor := "0078D7"
} else {
    BgColor := "1F1F1F", CardColor := "2D2D2D", TextColor := "FFFFFF"
    BtnColor := "3D3D3D", AccentColor := "0078D7"
}
Global Bind_QuickChange := ""
Global Bind_Turn180 := ""
Global Bind_Turn360 := ""
Global TurnAmt := 900
MyGui := Gui("-MinimizeBox -MaximizeBox", "RBX General Macro - Sniper Arena")
MyGui.BackColor := BgColor
MyGui.SetFont("s10 c" . TextColor, "Segoe UI")
MyGui.SetFont("s14 bold")
MyGui.AddText("x20 y15 w360 Center", "RBX General Macro - Sniper Arena")
MyGui.SetFont("s10 norm")
MyGui.AddProgress("x20 y55 w360 h45 Background" . CardColor . " Disabled")
MyGui.AddText("x30 y67 w150 BackgroundTrans", "Quicker Reload and Scope:")
Btn_QC := MyGui.AddButton("x240 y62 w130 h30 Background" . BtnColor, "[ Click to Bind ]")
Btn_QC.OnEvent("Click", (btn, info) => BindKey("QuickChange", btn))
MyGui.AddProgress("x20 y110 w360 h45 Background" . CardColor . " Disabled")
MyGui.AddText("x30 y122 w150 BackgroundTrans", "180° Snap Turn:")
Btn_180 := MyGui.AddButton("x240 y117 w130 h30 Background" . BtnColor, "[ Click to Bind ]")
Btn_180.OnEvent("Click", (btn, info) => BindKey("Turn180", btn))
MyGui.AddProgress("x20 y165 w360 h45 Background" . CardColor . " Disabled")
MyGui.AddText("x30 y177 w150 BackgroundTrans", "360° Spin Turn:")
Btn_360 := MyGui.AddButton("x240 y172 w130 h30 Background" . BtnColor, "[ Click to Bind ]")
Btn_360.OnEvent("Click", (btn, info) => BindKey("Turn360", btn))
MyGui.SetFont("s8 c888888")
MyGui.AddText("x20 y225 w360 Center", "Press F3 to Suspend/Pause Macro System.")
global PlaceStatusText := MyGui.AddText("x20 y246 w360 Center", "Place check: waiting for Roblox")
MyGui.OnEvent("Close", (*) => ExitApp())
MyGui.Show("w400 h280")
ReadPlaceId2(expectedPid) {
    try {
        raw := GetRobloxPlaceId()
        data := JSON.parse(raw)
    } catch as err {
        return {ok: false, message: "PlaceId read/JSON error: " err.Message}
    }
    if !(data is Map)
        return {ok: false, message: "PlaceId JSON must be an object"}
    if !data.Has("pid") || !data.Has("connected") || !data.Has("placeId")
        return {ok: false, message: "PlaceId fields missing"}
    try {
        robloxPid := Integer(data["pid"])
        placeId := Integer(data["placeId"])
    } catch {
        return {ok: false, message: "PlaceId PID or PlaceId is not numeric"}
    }
    if (robloxPid != expectedPid)
        return {ok: false, message: "PlaceId belongs to a different Roblox process"}
    if (data["connected"] != true)
        return {ok: false, message: data.Has("status") ? String(data["status"]) : "PlaceId disconnected"}
    if (placeId <= 0)
        return {ok: false, message: data.Has("status") ? String(data["status"]) : "PlaceId has no valid PlaceId"}
    return {ok: true, placeId: placeId, message: "Connected"}
}
RefreshPlaceCheck(*) {
    global CurrentPlaceId, ReaderSetupError, PlaceCheckMessage
    global LastBlockedPlaceId, BlockedPlaceReadCount
    if (ReaderSetupError != "") {
        CurrentPlaceId := 0
        LastBlockedPlaceId := 0
        BlockedPlaceReadCount := 0
        PlaceCheckMessage := ReaderSetupError
        UpdatePlaceStatus()
        return
    }
    pid := ProcessExist("RobloxPlayerBeta.exe")
    if !pid {
        CurrentPlaceId := 0
        LastBlockedPlaceId := 0
        BlockedPlaceReadCount := 0
        PlaceCheckMessage := "Roblox is not running"
        UpdatePlaceStatus()
        return
    }
    result := ReadPlaceId2(pid)
    if !result.ok {
        CurrentPlaceId := 0
        LastBlockedPlaceId := 0
        BlockedPlaceReadCount := 0
        PlaceCheckMessage := result.message
        UpdatePlaceStatus()
        return
    }
    CurrentPlaceId := result.placeId
    if IsConfiguredPlace(CurrentPlaceId) {
        LastBlockedPlaceId := 0
        BlockedPlaceReadCount := 0
        PlaceCheckMessage := "allowed"
        UpdatePlaceStatus()
        return
    }
    if (CurrentPlaceId = LastBlockedPlaceId)
        BlockedPlaceReadCount += 1
    else {
        LastBlockedPlaceId := CurrentPlaceId
        BlockedPlaceReadCount := 1
    }
    if (BlockedPlaceReadCount >= 2)
        PlaceCheckMessage := "blocked"
    else
        PlaceCheckMessage := "verifying"
    UpdatePlaceStatus()
}
UpdatePlaceStatus(*) {
    global CurrentPlaceId, PlaceCheckMessage, PlaceStatusText
    if WinActive("ahk_exe RobloxPlayerBeta.exe")
        activeText := "Roblox active"
    else
        activeText := "Roblox not active; keys pass through"
    if (CurrentPlaceId > 0)
        PlaceStatusText.Text := "Place check: " . PlaceCheckMessage . " (" . CurrentPlaceId . "); " . activeText
    else
        PlaceStatusText.Text := "Place check: " . PlaceCheckMessage . "; " . activeText
}
IsMacroContext(*) {
    global CurrentPlaceId, ReaderSetupError
    return (ReaderSetupError = "" && WinActive("ahk_exe RobloxPlayerBeta.exe") && IsConfiguredPlace(CurrentPlaceId))
}
IsConfiguredPlace(placeId) {
    global AllowedPlaceIds
    for allowedPlaceId in AllowedPlaceIds {
        if (placeId = allowedPlaceId)
            return true
    }
    return false
}
BindKey(FunctionName, ButtonObject) {
    ButtonObject.Text := "[ Press Any Key... ]"
    ih := InputHook("L1 M")
    ih.KeyOpt("{All}", "E")
    ih.Start()
    while (ih.InProgress) {
        for mouseKey in ["LButton", "RButton", "MButton", "XButton1", "XButton2"] {
            if GetKeyState(mouseKey, "P") {
                SetHotkey(mouseKey, FunctionName, ButtonObject)
                ih.Stop()
                return
            }
        }
        Sleep(10)
    }
    if (ih.EndKey != "") {
        SetHotkey(ih.EndKey, FunctionName, ButtonObject)
    }
}
SetHotkey(KeyPressed, FunctionName, ButtonObject) {
    Global Bind_QuickChange, Bind_Turn180, Bind_Turn360
    OldBind := (FunctionName == "QuickChange") ? Bind_QuickChange : (FunctionName == "Turn180") ? Bind_Turn180 : Bind_Turn360
    HotIf(IsMacroContext)
    if (OldBind != "") {
        try Hotkey("*" . OldBind, "Off")
    }
    if (FunctionName == "QuickChange")
        Bind_QuickChange := KeyPressed
    else if (FunctionName == "Turn180")
        Bind_Turn180 := KeyPressed
    else if (FunctionName == "Turn360")
        Bind_Turn360 := KeyPressed
    ButtonObject.Text := KeyPressed
    Hotkey("*" . KeyPressed, ExecuteAction.Bind(FunctionName), "On")
    HotIf()
}
ExecuteAction(ActionName, *) {
    if !IsMacroContext()
        return
    switch ActionName {
        case "QuickChange":
            Click("Right Down")
            Click("Down")
            Click("Up")
            Click("Right Up")
            Sleep(25)
            Send("{q Down}")
            Send("{q Up}")
            Send("{q Down}")
            Send("{q Up}")
        case "Turn180":
            DllCall("mouse_event", "UInt", 0x0001, "Int", TurnAmt, "Int", 0, "UInt", 0, "UPtr", 0)
        case "Turn360":
            Loop 2 {
                DllCall("mouse_event", "UInt", 0x0001, "Int", TurnAmt, "Int", 0, "UInt", 0, "UPtr", 0)
                Sleep 10
            }
    }
}
SetTimer(RefreshPlaceCheck, 1000)
SetTimer(UpdatePlaceStatus, 200)
RefreshPlaceCheck()
F3::Suspend(-1)
