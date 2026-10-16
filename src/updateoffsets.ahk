#Requires AutoHotkey v2.0
InitializeOffsets(saveDir := A_ScriptDir) {
    host := "offsets.imtheo.lol"
    versionPath := "/roblox/version"
    jsonPath := "/offsets.json"
    versionFile := saveDir "\offsets.version"
    jsonFile := saveDir "\offsets.json"
    try {
        liveVersion := HttpGet_Internal(host, versionPath)
    } catch Error as err {
        if FileExist(jsonFile) {
            return JsonParse_Internal(FileRead(jsonFile))
        }
        throw Error("Network request failed and no local cache exists:`n" err.Message)
    }
    cachedVersion := ""
    if FileExist(versionFile) {
        cachedVersion := FileRead(versionFile)
    }
    if (liveVersion != cachedVersion || !FileExist(jsonFile)) {
        try {
            jsonBody := HttpGet_Internal(host, jsonPath)
            if FileExist(jsonFile)
                FileDelete(jsonFile)
            if FileExist(versionFile)
                FileDelete(versionFile)
            FileAppend(jsonBody, jsonFile, "UTF-8")
            FileAppend(liveVersion, versionFile, "UTF-8")
        } catch Error as err {
            if FileExist(jsonFile)
                return JsonParse_Internal(FileRead(jsonFile))
            throw err
        }
    }
    return JsonParse_Internal(FileRead(jsonFile))
}
HttpGet_Internal(host, path) {
    whr := ComObject("WinHttp.WinHttpRequest.5.1")
    whr.Open("GET", "https://" host path, false)
    whr.Send()
    if (whr.Status != 200) {
        throw Error("HTTP status " whr.Status " for " path)
    }
    return whr.ResponseText
}
JsonParse_Internal(jsonString) {
    html := ComObject("HTMLFile")
    html.write('<meta http-equiv="X-UA-Compatible" content="IE=9">')
    return html.parentWindow.JSON.parse(jsonString)
}