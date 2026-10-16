#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ../libs/JSON.ahk
global ROBLOX_EXE := "RobloxPlayerBeta.exe"
global OFFSETS_PATH := A_ScriptDir "\offsets.json"
global READER_PID := 0
global READER_HANDLE := 0
global READER_MODULE_BASE := 0
global READER_OFFSETS := 0
OnExit(ShutdownReader)
GetRobloxPlaceId() {
    global ROBLOX_EXE, READER_PID, READER_HANDLE, READER_MODULE_BASE
    pid := ProcessExist(ROBLOX_EXE)
    if !pid {
        DetachReader()
        return '{"pid":0,"connected":false,"placeId":0,"status":"Roblox not running"}'
    }
    if (pid != READER_PID || !READER_HANDLE || !READER_MODULE_BASE) {
        DetachReader()
        try {
            AttachReader(pid)
        } catch as err {
            DetachReader()
            return '{"pid":' pid ',"connected":false,"placeId":0,"status":"Reader initialization failed: ' err.Message '"}'
        }
    }
    try {
        place := ReadPlaceId()
        if !place.ok
            return '{"pid":' pid ',"connected":true,"placeId":0,"status":"' place.status '"}'
        if (place.value = 0)
            return '{"pid":' pid ',"connected":true,"placeId":0,"status":"Reader ready; PlaceId is 0 (menu/loading or unavailable)"}'
        else
            return '{"pid":' pid ',"connected":true,"placeId":' place.value ',"status":"Reader ready; PlaceId read successfully"}'
    } catch as err {
        return '{"pid":' pid ',"connected":true,"placeId":0,"status":"Read failed; retrying: ' err.Message '"}'
    }
}
AttachReader(pid) {
    global READER_PID, READER_HANDLE, READER_MODULE_BASE, READER_OFFSETS
    hProcess := DllCall("Kernel32\OpenProcess", "UInt", 0x0410, "Int", false, "UInt", pid, "Ptr")
    if !hProcess
        throw Error("OpenProcess failed (Win32 error " A_LastError ")")
    READER_HANDLE := hProcess
    READER_PID := pid
    READER_MODULE_BASE := FindMainModuleBase(hProcess)
    if !READER_MODULE_BASE
        throw Error("Could not determine Roblox's main module base")
    READER_OFFSETS := LoadReaderOffsets()
    runningHash := GetProcessVersionHash(hProcess)
    offsetsHash := NormalizeVersionHash(READER_OFFSETS.version)
    if (runningHash != "" && offsetsHash != "" && runningHash != offsetsHash)
        throw Error("Offset build mismatch: process=" runningHash ", offsets=" offsetsHash ". Update offsets.json.")
}
FindMainModuleBase(hProcess) {
    moduleBuffer := Buffer(A_PtrSize * 1024, 0)
    bytesNeeded := 0
    ok := DllCall("Psapi\EnumProcessModulesEx", "Ptr", hProcess, "Ptr", moduleBuffer.Ptr, "UInt", moduleBuffer.Size, "UInt*", &bytesNeeded, "UInt", 0x03, "Int")
    if !ok
        throw Error("EnumProcessModulesEx failed (Win32 error " A_LastError ")")
    if (bytesNeeded < A_PtrSize)
        throw Error("No process modules were returned")
    return NumGet(moduleBuffer, 0, "Ptr")
}
LoadReaderOffsets() {
    global OFFSETS_PATH
    if !FileExist(OFFSETS_PATH)
        throw Error("offsets.json not found: " OFFSETS_PATH)
    try {
        parsed := JSON.parse(FileRead(OFFSETS_PATH, "UTF-8"))
    } catch as err {
        throw Error("Could not parse offsets.json: " err.Message)
    }
    if !(parsed is Map)
        throw Error("offsets.json root must be a JSON object")
    sectionName := parsed.Has("offsets") ? "offsets" : (parsed.Has("Offsets") ? "Offsets" : "")
    if (sectionName = "")
        throw Error("Missing 'offsets' section")
    nested := parsed[sectionName]
    if !(nested is Map)
        throw Error("The offsets section must be a JSON object")
    fakePointer := ReadOffset(nested, "FakeDataModel", "Pointer")
    realDataModel := ReadOffset(nested, "FakeDataModel", "RealDataModel")
    placeId := ReadOffset(nested, "DataModel", "PlaceId")
    if (fakePointer <= 0)
        throw Error("Missing or invalid FakeDataModel.Pointer")
    if (realDataModel <= 0)
        throw Error("Missing or invalid FakeDataModel.RealDataModel")
    if (placeId <= 0)
        throw Error("Missing or invalid DataModel.PlaceId")
    version := ""
    if parsed.Has("version")
        version := String(parsed["version"])
    else if parsed.Has("Roblox Version")
        version := String(parsed["Roblox Version"])
    return { fakePointer: fakePointer, realDataModel: realDataModel, placeId: placeId, visualEnginePointer: ReadOffset(nested, "VisualEngine", "Pointer"), visualEngineFakeDataModel: ReadOffset(nested, "VisualEngine", "FakeDataModel"), version: version }
}
ReadOffset(root, category, field) {
    if !root.Has(category)
        return 0
    section := root[category]
    if !(section is Map) || !section.Has(field)
        return 0
    try {
        value := Integer(section[field])
    } catch {
        return 0
    }
    if (value <= 0 || value > 0x7FFFFFFF)
        return 0
    return value
}
ReadPlaceId() {
    global READER_OFFSETS, READER_MODULE_BASE
    dataModel := ResolveDataModel()
    if !IsValidPointer(dataModel)
        return {ok: false, value: 0, status: "Reader attached; DataModel pointer is not available yet"}
    result := ReadRemote(dataModel + READER_OFFSETS.placeId, 8, "Int64")
    if !result.ok
        return {ok: false, value: 0, status: "DataModel found, but PlaceId memory read failed (Win32 error " result.error ")"}
    placeId := result.value
    if (placeId < 0 || placeId > 1000000000000000)
        return {ok: false, value: 0, status: "PlaceId value failed sanity checks; offsets may not match this build"}
    return {ok: true, value: placeId, status: "PlaceId read successfully"}
}
ResolveDataModel() {
    global READER_OFFSETS, READER_MODULE_BASE
    fakeAddress := READER_MODULE_BASE + READER_OFFSETS.fakePointer
    first := ReadRemote(fakeAddress, 8, "UPtr")
    if first.ok && IsValidPointer(first.value) {
        second := ReadRemote(first.value + READER_OFFSETS.realDataModel, 8, "UPtr")
        if second.ok && IsValidPointer(second.value)
            return second.value
    }
    if (READER_OFFSETS.visualEnginePointer > 0 && READER_OFFSETS.visualEngineFakeDataModel > 0) {
        veResult := ReadRemote(READER_MODULE_BASE + READER_OFFSETS.visualEnginePointer, 8, "UPtr")
        if veResult.ok && IsValidPointer(veResult.value) {
            fakeResult := ReadRemote(veResult.value + READER_OFFSETS.visualEngineFakeDataModel, 8, "UPtr")
            if fakeResult.ok && IsValidPointer(fakeResult.value) {
                dmResult := ReadRemote(fakeResult.value + READER_OFFSETS.realDataModel, 8, "UPtr")
                if dmResult.ok && IsValidPointer(dmResult.value)
                    return dmResult.value
            }
        }
    }
    return 0
}
ReadRemote(address, byteCount, valueType) {
    global READER_HANDLE
    if !IsValidPointer(address)
        return {ok: false, value: 0, error: 87}
    buff := Buffer(byteCount, 0)
    bytesRead := 0
    ok := DllCall("Kernel32\ReadProcessMemory", "Ptr", READER_HANDLE, "Ptr", address, "Ptr", buff.Ptr, "UPtr", byteCount, "UPtr*", &bytesRead, "Int")
    if (!ok || bytesRead != byteCount)
        return {ok: false, value: 0, error: A_LastError}
    return {ok: true, value: NumGet(buff, 0, valueType), error: 0}
}
IsValidPointer(value) {
    return value && value >= 0x10000 && value <= 0x00007FFFFFFFFFFF
}
GetProcessVersionHash(hProcess) {
    try {
        buffer := Buffer(2048, 0)
        charCount := 1024
        ok := DllCall("Kernel32\QueryFullProcessImageNameW", "Ptr", hProcess, "UInt", 0, "Ptr", buffer.Ptr, "UInt*", &charCount, "Int")
        if !ok
            return ""
        exePath := StrGet(buffer, charCount, "UTF-16")
        if RegExMatch(exePath, "i)version-([a-f0-9]+)", &match)
            return StrLower(match[1])
    } catch {
    }
    return ""
}
NormalizeVersionHash(value) {
    value := String(value)
    if RegExMatch(value, "i)version-([a-f0-9]+)", &match)
        return StrLower(match[1])
    if RegExMatch(value, "i)^([a-f0-9]{8,})$", &match)
        return StrLower(match[1])
    return ""
}
DetachReader() {
    global READER_PID, READER_HANDLE, READER_MODULE_BASE, READER_OFFSETS
    if READER_HANDLE
        DllCall("Kernel32\CloseHandle", "Ptr", READER_HANDLE)
    READER_PID := 0
    READER_HANDLE := 0
    READER_MODULE_BASE := 0
    READER_OFFSETS := 0
}
ShutdownReader(*) {
    DetachReader()
}