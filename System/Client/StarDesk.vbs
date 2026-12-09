' StarDesk.vbs - the game menu's "StarDesk" card, and StarDesk at logon (28 Nov 2026, the owner: "open it as soon as a
' client boots"). StarDesk (remote desktop, GearUP) is installed on each client by Client-StarDesk.ps1 (Client-Install step 1x,
' Settings ClientStarDesk); it saves where StarDesk.exe is in HKLM\SOFTWARE\OSYNC\StarDesk\Exe.
'   StarDesk.vbs         the menu card: opens StarDesk (a 2nd start just brings its window up)
'   StarDesk.vbs /boot   task OSYNC-StarDeskStart at logon: waits up to 5 min for the boot setup to finish installing it,
'                        then opens it once - only when it is not running in a user session already
' Keep this file here with this name: the game menu and the logon task point at it.
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
boot = False
If WScript.Arguments.Count > 0 Then boot = (LCase(WScript.Arguments(0)) = "/boot")

Function FindExe()
  FindExe = ""
  Dim p
  On Error Resume Next
  p = sh.RegRead("HKLM\SOFTWARE\OSYNC\StarDesk\Exe")
  On Error GoTo 0
  If p <> "" Then
    If fso.FileExists(p) Then FindExe = p : Exit Function
  End If
  For Each p In Array(sh.ExpandEnvironmentStrings("%ProgramW6432%") & "\StarDesk\StarDesk.exe", _
                      sh.ExpandEnvironmentStrings("%ProgramFiles%") & "\StarDesk\StarDesk.exe", _
                      sh.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\StarDesk\StarDesk.exe")
    If fso.FileExists(p) Then FindExe = p : Exit Function
  Next
End Function

Function RunningForUser()
  RunningForUser = False
  Dim wmi, procs, pr
  Set wmi = GetObject("winmgmts:\\.\root\cimv2")
  Set procs = wmi.ExecQuery("SELECT SessionId FROM Win32_Process WHERE Name = 'StarDesk.exe'")
  For Each pr In procs
    If pr.SessionId <> 0 Then RunningForUser = True
  Next
End Function

exe = FindExe()
If boot Then
  For i = 1 To 60
    If exe <> "" Then Exit For
    WScript.Sleep 5000
    exe = FindExe()
  Next
  If exe = "" Then WScript.Quit 0
  If RunningForUser() Then WScript.Quit 0
ElseIf exe = "" Then
  sh.Popup "StarDesk is not on this PC yet (Settings ClientStarDesk, installed at boot).", 15, "OSYNC", 48
  WScript.Quit 1
End If
sh.CurrentDirectory = fso.GetParentFolderName(exe)
sh.Run """" & exe & """", 1, False
