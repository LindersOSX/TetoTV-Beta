; Generated payload paths/version are supplied by build_windows_package.ps1.
; Per-user, unsigned test installer. No account data or network operations.
Unicode true
RequestExecutionLevel user
SetCompressor zlib
ManifestDPIAware true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
!include "WinVer.nsh"
!include "FileFunc.nsh"
!include "nsDialogs.nsh"
!define PRODUCT_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\TetoTV"
!define PRODUCT_MARKER "tetotv-windows-x64-v1"
Var DesktopShortcut
Var DesktopShortcutControl
Var DesktopShortcutOwned
Name "TetoTV ${APP_VERSION} (unsigned test build)"
OutFile "${INSTALLER_FILE}"
InstallDir "$LOCALAPPDATA\Programs\TetoTV"
VIProductVersion "${APP_NUMERIC_VERSION}"
VIAddVersionKey "ProductName" "TetoTV"
VIAddVersionKey "FileDescription" "TetoTV per-user test installer"
VIAddVersionKey "FileVersion" "${APP_NUMERIC_VERSION}"
VIAddVersionKey "ProductVersion" "${APP_VERSION}+${APP_BUILD}"
VIAddVersionKey "LegalCopyright" "TetoTV contributors"
Icon "${APP_ICON}"
UninstallIcon "${APP_ICON}"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "TetoTV for Windows"
!define MUI_WELCOMEPAGE_TEXT "Install TetoTV ${APP_VERSION} for your Windows account.$\r$\n$\r$\nThis is an unsigned local test build. No administrator access is requested.$\r$\n$\r$\nSettings and downloads are kept separately and are not removed when you uninstall. Close TetoTV before continuing."
!insertmacro MUI_PAGE_WELCOME
Page custom TetoOptionsCreate TetoOptionsLeave
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_NOAUTOCLOSE
!define MUI_FINISHPAGE_TEXT "TetoTV is installed. Select Finish to start watching.$\r$\n$\r$\nYour existing Windows settings remain in place."
; MUI's Run checkbox is checked by default. Finish pages do not execute in
; silent installs, and a user can uncheck this option without changing setup.
!define MUI_FINISHPAGE_RUN "$INSTDIR\TetoTV.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Launch TetoTV"
!define MUI_FINISHPAGE_RUN_FUNCTION TetoLaunchApplication
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Function TetoOptionsCreate
  !insertmacro MUI_HEADER_TEXT "Installation options" "Choose how to open TetoTV."
  nsDialogs::Create 1018
  Pop $0
  ${If} $0 == error
    Abort
  ${EndIf}
  ${NSD_CreateCheckbox} 0 8u 100% 14u "Create a desktop shortcut"
  Pop $DesktopShortcutControl
  ${NSD_SetState} $DesktopShortcutControl $DesktopShortcut
  ${NSD_CreateLabel} 0 32u 100% 36u "TetoTV is always added to your Start menu. The desktop shortcut is optional and only applies to your Windows account."
  Pop $0
  nsDialogs::Show
FunctionEnd

Function TetoOptionsLeave
  ${NSD_GetState} $DesktopShortcutControl $DesktopShortcut
FunctionEnd

; Never follow a junction/symlink when installing or removing payload files.
!macro TetoCheckPath TARGET
  System::Call 'kernel32::GetFileAttributesW(w "${TARGET}") i .r0'
  ${If} $0 != -1
    IntOp $0 $0 & 0x400
    ${If} $0 != 0
      MessageBox MB_OK|MB_ICONSTOP "A TetoTV installation path is redirected. No further files will be changed."
      Abort
    ${EndIf}
  ${EndIf}
!macroend

!macro TetoCheckRunning
  FindWindow $0 "FLUTTER_RUNNER_WIN32_WINDOW" "TetoTV"
  ${If} $0 != 0
    MessageBox MB_OK|MB_ICONSTOP "Close TetoTV first, then run this installer or uninstaller again. Your app will not be forcibly stopped."
    Abort
  ${EndIf}
!macroend

Function TetoLaunchApplication
  !insertmacro TetoCheckPath "$INSTDIR\TetoTV.exe"
  SetOutPath "$INSTDIR"
  ExecShell "open" "$INSTDIR\TetoTV.exe"
FunctionEnd

Function .onInit
  StrCpy $DesktopShortcut ${BST_CHECKED}
  ; The updater starts this process before closing itself. Wait only for the
  ; exact numeric parent PID; never force-kill the app or skip running checks.
  ${GetParameters} $R0
  ClearErrors
  ${GetOptions} $R0 "/UPGRADEPID=" $R1
  ${IfNot} ${Errors}
    StrLen $R2 $R1
    ${If} $R2 < 1
      Abort
    ${EndIf}
    ${If} $R2 > 10
      Abort
    ${EndIf}
    StrCpy $R3 0
    ${DoWhile} $R3 < $R2
      StrCpy $R4 $R1 1 $R3
      ${Switch} $R4
        ${Case} "0"
        ${Case} "1"
        ${Case} "2"
        ${Case} "3"
        ${Case} "4"
        ${Case} "5"
        ${Case} "6"
        ${Case} "7"
        ${Case} "8"
        ${Case} "9"
          ${Break}
        ${Default}
          Abort
      ${EndSwitch}
      IntOp $R3 $R3 + 1
    ${Loop}
    System::Call 'kernel32::OpenProcess(i 0x100000, i 0, i R1) p .R2'
    ${If} $R2 != 0
      System::Call 'kernel32::WaitForSingleObject(p R2, i 30000) i .R3'
      System::Call 'kernel32::CloseHandle(p R2)'
      ${If} $R3 != 0
        MessageBox MB_OK|MB_ICONSTOP "TetoTV has not finished closing. Close playback and retry the update."
        Abort
      ${EndIf}
    ${EndIf}
  ${EndIf}
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "This TetoTV build requires 64-bit Windows."
    Abort
  ${EndIf}
  ${IfNot} ${AtLeastWin10}
    MessageBox MB_OK|MB_ICONSTOP "TetoTV requires Windows 10 or newer."
    Abort
  ${EndIf}
  SetRegView 64
  SetShellVarContext current
  ; Ignore /D= overrides: the test installer owns exactly this product folder.
  StrCpy $INSTDIR "$LOCALAPPDATA\Programs\TetoTV"
  !insertmacro TetoCheckPath "$LOCALAPPDATA\Programs"
  !insertmacro TetoCheckPath "$INSTDIR"
  !insertmacro TetoCheckPath "$INSTDIR\.tetotv-install.ini"
  !insertmacro TetoCheckPath "$INSTDIR\Uninstall.exe"
  !insertmacro TetoCheckPath "$SMPROGRAMS\TetoTV"
  !insertmacro TetoCheckRunning
  IfFileExists "$INSTDIR\*.*" 0 init_done
  ReadINIStr $0 "$INSTDIR\.tetotv-install.ini" "TetoTV" "product"
  ${If} $0 != "${PRODUCT_MARKER}"
    MessageBox MB_OK|MB_ICONSTOP "The TetoTV installation folder already contains unrecognized files. Move that folder aside before installing."
    Abort
  ${EndIf}
  init_done:
FunctionEnd

Section "TetoTV"
  ReadINIStr $DesktopShortcutOwned "$INSTDIR\.tetotv-install.ini" "TetoTV" "desktopShortcut"
  ${If} $DesktopShortcutOwned != "1"
    StrCpy $DesktopShortcutOwned 0
  ${EndIf}
  !include "${CHECK_INCLUDE}"
  !include "${PAYLOAD_INCLUDE}"
  WriteINIStr "$INSTDIR\.tetotv-install.ini" "TetoTV" "product" "${PRODUCT_MARKER}"
  WriteINIStr "$INSTDIR\.tetotv-install.ini" "TetoTV" "version" "${APP_VERSION}+${APP_BUILD}"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateDirectory "$SMPROGRAMS\TetoTV"
  CreateShortcut "$SMPROGRAMS\TetoTV\TetoTV.lnk" "$INSTDIR\TetoTV.exe"
  CreateShortcut "$SMPROGRAMS\TetoTV\Uninstall TetoTV.lnk" "$INSTDIR\Uninstall.exe"
  ${If} $DesktopShortcut == ${BST_CHECKED}
    ; Do not overwrite a pre-existing user file or claim ownership of it.
    IfFileExists "$DESKTOP\TetoTV.lnk" desktop_shortcut_done
    ClearErrors
    CreateShortcut "$DESKTOP\TetoTV.lnk" "$INSTDIR\TetoTV.exe"
    ${If} ${Errors}
      MessageBox MB_OK|MB_ICONEXCLAMATION "The desktop shortcut could not be created. You can still open TetoTV from the Start menu."
    ${Else}
      StrCpy $DesktopShortcutOwned 1
    ${EndIf}
  ${EndIf}
  desktop_shortcut_done:
  WriteINIStr "$INSTDIR\.tetotv-install.ini" "TetoTV" "desktopShortcut" "$DesktopShortcutOwned"
  WriteRegStr HKCU "${PRODUCT_KEY}" "DisplayName" "TetoTV"
  WriteRegStr HKCU "${PRODUCT_KEY}" "DisplayVersion" "${APP_VERSION}+${APP_BUILD}"
  ; Refresh on every successful setup, including same-build reinstallation.
  ; This local timestamp is never transmitted in installation notices.
  System::Alloc 8
  Pop $0
  ${If} $0 != 0
  System::Call 'kernel32::GetSystemTimeAsFileTime(p r0)'
  System::Call '*$0(l .r1)'
  System::Free $0
  WriteRegStr HKCU "${PRODUCT_KEY}" "InstallRevision" "$1"
  ${EndIf}
  WriteRegStr HKCU "${PRODUCT_KEY}" "DisplayIcon" "$INSTDIR\TetoTV.exe"
  WriteRegStr HKCU "${PRODUCT_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${PRODUCT_KEY}" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
  WriteRegDWORD HKCU "${PRODUCT_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${PRODUCT_KEY}" "NoRepair" 1
SectionEnd

Function un.onInit
  SetRegView 64
  SetShellVarContext current
  GetFullPathName $0 "$LOCALAPPDATA\Programs\TetoTV"
  GetFullPathName $1 "$INSTDIR"
  ${If} $0 != $1
    MessageBox MB_OK|MB_ICONSTOP "Run the uninstaller from its original TetoTV installation folder."
    Abort
  ${EndIf}
  !insertmacro TetoCheckPath "$LOCALAPPDATA\Programs"
  !insertmacro TetoCheckPath "$INSTDIR"
  !insertmacro TetoCheckPath "$INSTDIR\.tetotv-install.ini"
  !insertmacro TetoCheckPath "$INSTDIR\Uninstall.exe"
  !insertmacro TetoCheckPath "$SMPROGRAMS\TetoTV"
  !insertmacro TetoCheckRunning
  ReadINIStr $0 "$INSTDIR\.tetotv-install.ini" "TetoTV" "product"
  ${If} $0 != "${PRODUCT_MARKER}"
    MessageBox MB_OK|MB_ICONSTOP "The installation marker is missing or invalid. No files will be removed."
    Abort
  ${EndIf}
FunctionEnd

Section "Uninstall"
  ReadINIStr $DesktopShortcutOwned "$INSTDIR\.tetotv-install.ini" "TetoTV" "desktopShortcut"
  !include "${CHECK_INCLUDE}"
  ; Removes this app's scheduled toasts without starting Flutter or networking.
  ExecWait '"$INSTDIR\TetoTV.exe" --unregister-notifications'
  ; Exact build-time manifest, not a wildcard or recursive folder deletion.
  !include "${UNINSTALL_INCLUDE}"
  Delete "$INSTDIR\.tetotv-install.ini"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\TetoTV\TetoTV.lnk"
  Delete "$SMPROGRAMS\TetoTV\Uninstall TetoTV.lnk"
  Delete "$SMPROGRAMS\TetoTV\TetoTV notifications.lnk"
  ${If} $DesktopShortcutOwned == "1"
    Delete "$DESKTOP\TetoTV.lnk"
  ${EndIf}
  RMDir "$SMPROGRAMS\TetoTV"
  DeleteRegKey HKCU "${PRODUCT_KEY}"
  ; Deliberately do not touch APPDATA, custom media or account storage.
SectionEnd
