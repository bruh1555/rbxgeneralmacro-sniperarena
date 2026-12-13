#Requires AutoHotkey v2.0

InitializeOffsets(saveDir := A_ScriptDir) {
    url := "https://rbxoffsets.com/api/v1/windows/offsets/latest/json"
    DirCreate(saveDir)

    jsonFile := saveDir "\offsets.json"
    tempFile := jsonFile ".tmp"

    try {
        jsonBody := HttpGet_Internal(url)
        parsed := JsonParse_Internal(jsonBody)

        if FileExist(tempFile)
            FileDelete(tempFile)

        FileAppend(jsonBody, tempFile, "UTF-8")

        if FileExist(jsonFile)
            FileDelete(jsonFile)

        FileMove(tempFile, jsonFile)

        return parsed
    } catch Error as err {
        if FileExist(tempFile)
            FileDelete(tempFile)

        if FileExist(jsonFile)
            return JsonParse_Internal(FileRead(jsonFile, "UTF-8"))

        throw Error("Download failed and no local cache exists:`n" err.Message)
    }
}

HttpGet_Internal(url) {
    whr := ComObject("WinHttp.WinHttpRequest.5.1")
    whr.Open("GET", url, false)
    whr.Send()

    if (whr.Status != 200)
        throw Error("HTTP status " whr.Status)

    return whr.ResponseText
}

JsonParse_Internal(jsonString) {
    html := ComObject("HTMLFile")
    html.write('<meta http-equiv="X-UA-Compatible" content="IE=9">')
    return html.parentWindow.JSON.parse(jsonString)
}
