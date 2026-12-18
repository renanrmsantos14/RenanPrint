; RenanPrint CI installer: wraps the deployed install tree (cmake --install + windeployqt).
; makensis /DVERSION=x.y.z /DSTAGE=<install tree> /DEXE=snow_shot.exe /DOUTFILE=<setup.exe>
Unicode true
!include "MUI2.nsh"
!include "x64.nsh"

!define PRODUCT "RenanPrint"
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${PRODUCT}"

Name "${PRODUCT} ${VERSION}"
OutFile "${OUTFILE}"
InstallDir "$PROGRAMFILES64\${PRODUCT}"
InstallDirRegKey HKLM "Software\${PRODUCT}" "InstallDir"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
ManifestDPIAware true

!define MUI_ICON "${STAGE}\..\snow_shot\resources\app-icon.ico"
!define MUI_UNICON "${STAGE}\..\snow_shot\resources\app-icon.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\bin\${EXE}"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "PortugueseBR"
!insertmacro MUI_LANGUAGE "English"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "${PRODUCT} requer Windows x64."
    Abort
  ${EndIf}
  SetRegView 64
FunctionEnd

Section "Install"
  ; Stop only the copy running from this install dir so its files can be replaced.
  ; Never by image name: the upstream Snow Shot shares the executable name.
  nsExec::Exec `powershell -NoProfile -NonInteractive -WindowStyle Hidden -Command "Get-Process | Where-Object { $$_.Path -eq '$INSTDIR\bin\${EXE}' } | Stop-Process -Force"`
  SetOutPath "$INSTDIR"
  File /r "${STAGE}\*.*"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  CreateShortCut "$SMPROGRAMS\${PRODUCT}.lnk" "$INSTDIR\bin\${EXE}"
  WriteRegStr HKLM "Software\${PRODUCT}" "InstallDir" "$INSTDIR"
  WriteRegStr HKLM "${UNINSTALL_KEY}" "DisplayName" "${PRODUCT}"
  WriteRegStr HKLM "${UNINSTALL_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKLM "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\bin\${EXE}"
  WriteRegStr HKLM "${UNINSTALL_KEY}" "Publisher" "RenanPrint"
  WriteRegStr HKLM "${UNINSTALL_KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegDWORD HKLM "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINSTALL_KEY}" "NoRepair" 1
SectionEnd

Function un.onInit
  SetRegView 64
FunctionEnd

Section "Uninstall"
  nsExec::Exec `powershell -NoProfile -NonInteractive -WindowStyle Hidden -Command "Get-Process | Where-Object { $$_.Path -eq '$INSTDIR\bin\${EXE}' } | Stop-Process -Force"`
  Delete "$SMPROGRAMS\${PRODUCT}.lnk"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKLM "${UNINSTALL_KEY}"
  DeleteRegKey HKLM "Software\${PRODUCT}"
SectionEnd
