' Helper script to run commands hidden (no console popup)
' Usage: wscript.exe //nologo "run-hidden.vbs" powershell.exe -Command "Stop-Service com.docker.service"
Set args = WScript.Arguments
If args.Count = 0 Then
    WScript.Echo "Usage: wscript.exe //nologo run-hidden.vbs <command> [args...]"
    WScript.Quit 1
End If

cmd = args(0)
cmdArgs = ""
For i = 1 To args.Count - 1
    ' Only re-quote args that contain spaces
    If InStr(args(i), " ") > 0 Then
        cmdArgs = cmdArgs & " """ & args(i) & """"
    Else
        cmdArgs = cmdArgs & " " & args(i)
    End If
Next

Set sh = CreateObject("WScript.Shell")
sh.Run cmd & cmdArgs, 0, True ' 0 = hidden, True = wait for completion