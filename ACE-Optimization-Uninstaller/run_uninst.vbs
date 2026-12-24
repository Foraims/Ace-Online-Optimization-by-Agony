' ACE Online Optimization Mod - uninstaller launcher
' Konsol/kara pencere YOK; kucuk bir pencere acilir:
'   oyun klasoru yolu (otomatik bulunursa dolu, bulunamazsa bos -> Browse...)
'   + "Uninstall" ve "Close" dugmeleri.
' Basari/hata mesajlarini PowerShell penceresi gosterir; VBS yalniz baslatma
' hatasi veya beklenmeyen cikis kodu icin MsgBox gosterir.
Option Explicit

Dim sh, fso, dir, cmd, rc
Set sh  = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
sh.CurrentDirectory = dir

cmd = "powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ _
      & dir & "\INSTALLER.ps1"" -Mode UninstallFull"

On Error Resume Next
rc = sh.Run(cmd, 0, True)
If Err.Number <> 0 Then
    MsgBox "Could not start the uninstaller." & vbCrLf & vbCrLf & Err.Description, _
           16, "ACE Online Optimization Mod"
ElseIf rc = 0 Then
    ' uninstalled - the window already showed the result
ElseIf rc = 3 Then
    ' closed without uninstalling - nothing to say
ElseIf rc = 2 Then
    MsgBox "The ACE Online folder could not be found." & vbCrLf & vbCrLf & _
           "Run the uninstaller again and select the folder that contains " & _
           "ACEonline.atm.", 16, "ACE Online Optimization Mod"
Else
    MsgBox "The uninstaller finished with errors (code " & rc & ")." & vbCrLf & vbCrLf & _
           "Close ACE Online and try again.", _
           16, "ACE Online Optimization Mod"
End If
