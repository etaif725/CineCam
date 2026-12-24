Option Explicit
Dim sh, fso, root, cmd
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
root = fso.GetParentFolderName(WScript.ScriptFullName)
cmd = "powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & root & "\install.ps1"""
If WScript.Arguments.Count > 0 Then
    cmd = cmd & " -Target """ & WScript.Arguments(0) & """"
End If
WScript.Quit sh.Run(cmd, 0, True)
