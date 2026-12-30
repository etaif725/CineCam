Option Explicit
Dim sh, fso, root, cmd, first
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
root = fso.GetParentFolderName(WScript.ScriptFullName)
cmd = "powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & root & "\install.ps1"""
first = 0
If WScript.Arguments.Count > 0 Then
    If LCase(WScript.Arguments(0)) = "-uninstall" Then
        cmd = cmd & " -Uninstall"
        first = 1
    End If
End If
If WScript.Arguments.Count > first Then
    cmd = cmd & " -Target """ & WScript.Arguments(first) & """"
End If
WScript.Quit sh.Run(cmd, 0, True)
