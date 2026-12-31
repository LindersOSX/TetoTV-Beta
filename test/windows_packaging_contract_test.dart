import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('installer uses four-part numeric versions for both channels', () {
    final installer = File(
      'tool/release/windows_installer.nsi',
    ).readAsStringSync();
    final recipe = File(
      'tool/release/build_windows_package.ps1',
    ).readAsStringSync();
    expect(installer, contains(r'VIProductVersion "${APP_NUMERIC_VERSION}"'));
    expect(installer, isNot(contains(r'VIProductVersion "${APP_VERSION}.0"')));
    expect(recipe, contains(r'/DAPP_NUMERIC_VERSION=$expectedNumericVersion'));
    expect(recipe, contains(r'if ($PublicVersion) { "$version.0.0" }'));
    expect(recipe, contains(r'else { "$version.0" }'));
  });

  test(
    'Windows installer stays per-user and removes only its payload manifest',
    () {
      final installer = File(
        'tool/release/windows_installer.nsi',
      ).readAsStringSync();
      expect(installer, contains('RequestExecutionLevel user'));
      expect(installer, contains('SetShellVarContext current'));
      expect(installer, contains('GetFullPathName'));
      expect(installer, contains('TetoCheckPath'));
      expect(installer, contains('TetoCheckRunning'));
      expect(installer, contains('UNINSTALL_INCLUDE'));
      expect(installer, isNot(contains('RMDir /r')));
      expect(installer, isNot(contains(r'Delete "$INSTDIR\*')));
      expect(installer, isNot(contains('DeleteRegKey HKLM')));
      expect(
        installer,
        contains('MUI_FINISHPAGE_RUN_FUNCTION TetoLaunchApplication'),
      );
      expect(installer, contains(r'ExecShell "open" "$INSTDIR\TetoTV.exe"'));
      expect(installer, isNot(contains('MUI_FINISHPAGE_RUN_NOTCHECKED')));
      expect(installer, isNot(contains('taskkill')));
    },
  );

  test('Windows packaging derives version from the Android/shared source', () {
    final recipe = File(
      'tool/release/build_windows_package.ps1',
    ).readAsStringSync();
    expect(recipe, contains('pubspec.yaml'));
    expect(recipe, contains('Refusing to overwrite'));
    expect(recipe, contains('Non-x64 native file'));
    expect(recipe, contains('ZIP content mismatch'));
    expect(recipe, contains('payload-manifest.json'));
    expect(recipe, isNot(contains('1.0.84')));
    final readme = File(
      'tool/release/windows_test_build_README.txt',
    ).readAsStringSync();
    expect(readme, contains('@APP_VERSION@'));
    expect(readme, contains('@APP_BUILD@'));
  });

  test('installer offers a default-on, per-user desktop shortcut', () {
    final installer = File(
      'tool/release/windows_installer.nsi',
    ).readAsStringSync();
    expect(
      installer,
      contains('Page custom TetoOptionsCreate TetoOptionsLeave'),
    );
    expect(installer, contains(r'StrCpy $DesktopShortcut ${BST_CHECKED}'));
    expect(installer, contains('Create a desktop shortcut'));
    expect(
      installer,
      contains(r'${NSD_GetState} $DesktopShortcutControl $DesktopShortcut'),
    );
    expect(
      installer,
      contains(r'CreateShortcut "$DESKTOP\TetoTV.lnk" "$INSTDIR\TetoTV.exe"'),
    );
    expect(
      installer,
      contains(r'IfFileExists "$DESKTOP\TetoTV.lnk" desktop_shortcut_done'),
    );
    expect(installer, contains(r'${If} $DesktopShortcutOwned == "1"'));
    expect(installer, contains(r'Delete "$DESKTOP\TetoTV.lnk"'));
  });

  test(
    'Windows file pickers do not introduce another Android picker runtime',
    () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final lock = File('pubspec.lock').readAsStringSync();
      expect(pubspec, contains('file_selector_windows: 0.9.3+6'));
      expect(lock, isNot(contains('  file_selector_android:')));
      expect(lock, isNot(contains('  url_launcher_android:')));
      final adapter = File(
        'lib/core/platform/windows_desktop_bridge.dart',
      ).readAsStringSync();
      expect(adapter, contains('FileSelectorWindows()'));
      expect(
        adapter,
        contains('SaveDialogOptions(suggestedName: suggestedName)'),
      );
    },
  );
}
