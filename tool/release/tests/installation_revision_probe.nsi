; Isolated test of the install marker conversion. No app install or registry writes.
Unicode true
SilentInstall silent
RequestExecutionLevel user
OutFile "${PROBE_EXE}"
!include "LogicLib.nsh"
Section
  System::Alloc 8
  Pop $0
  ${If} $0 == 0
    SetErrorLevel 1
    Quit
  ${EndIf}
  System::Call 'kernel32::GetSystemTimeAsFileTime(p r0)'
  System::Call '*$0(l .r1)'
  System::Free $0
  FileOpen $2 "${PROBE_OUTPUT}" w
  FileWrite $2 "$1"
  FileClose $2
  SetErrorLevel 0
SectionEnd
