' SunshineFull.vbs - at logon: Sunshine "in full" for the user who logs on (21 Nov 2026, the owner: the customer's microphone
' works only when the whole Sunshine runs, not the streaming service alone).
' Keep this file here with this name: the client image's task OSYNC-SunshineFull (Client-Install step 0c) points at it.
' The task runs it as the user who logs on, with that user's highest rights. It starts System\Scripts\Client-SunshineFull.ps1
' hidden and returns at once: that script stops the service SunshineService (after a stream in progress has ended), starts
' sunshine.exe from the same folder as this user and keeps it running. Log: C:\Users\Public\OSYNC-SunshineFull.log
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
ps1 = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName)) & "\Scripts\Client-SunshineFull.ps1"
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1 & """", 0, False
