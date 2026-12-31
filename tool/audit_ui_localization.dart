// Read-only UI translation coverage audit; see docs/LOCALIZATION.md.
// ignore_for_file: avoid_print
import 'dart:io';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:anime_tv/core/localization/catalogs/catalog_registry.dart';

void main(List<String> args) {
  final audit = auditUiLocalizations();
  for (final entry in audit.missing.entries) {
    print('MISSING ${entry.key}\n  ${entry.value.join("\n  ")}');
  }
  if (args.contains('--raw')) {
    for (final item in audit.raw) {
      print('RAW $item');
    }
  }
  print(
    'Catalog keys (including uppercase aliases): ${audit.keyCount}. Missing literal messages: ${audit.missing.length}. Raw Text literals: ${audit.raw.length}.',
  );
  if (audit.missing.isNotEmpty || audit.raw.isNotEmpty) exitCode = 1;
}

({Map<String, Set<String>> missing, List<String> raw, int keyCount})
auditUiLocalizations() {
  return auditUiLocalizationSources(
    Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (file) =>
              file.path.endsWith('.dart') &&
              !file.path.contains('localization'),
        )
        .map((file) => (path: file.path, content: file.readAsStringSync())),
  );
}

/// Same scanner for repository files and in-memory audit regression fixtures.
({Map<String, Set<String>> missing, List<String> raw, int keyCount})
auditUiLocalizationSources(Iterable<({String path, String content})> sources) {
  final keys = <String>{for (final c in translationCatalogs) ...c['es']!.keys};
  keys.addAll(
    keys
        .where((key) => !key.contains('{'))
        .map((key) => key.toUpperCase())
        .toList(),
  );
  final missing = <String, Set<String>>{};
  final raw = <String>[];
  for (final sourceFile in sources) {
    final result = parseString(
      content: sourceFile.content,
      path: sourceFile.path,
    );
    result.unit.accept(
      _Audit((node, source, translated) {
        if (!RegExp(r'[a-zA-Z]{2}').hasMatch(source)) return;
        final where =
            '${sourceFile.path}:${result.lineInfo.getLocation(node.offset).lineNumber}';
        if (translated) {
          if (!keys.contains(source) &&
              !_unchangedLabels.contains(source) &&
              !source.startsWith('http') &&
              !source.startsWith('stremio://')) {
            (missing[source] ??= {}).add(where);
          }
        } else if (!_unchangedLabels.contains(source)) {
          raw.add('$where: $source');
        }
      }),
    );
  }
  return (missing: missing, raw: raw, keyCount: keys.length);
}

// Protocol names, examples, units, brands and copyright attribution stay exact.
const _unchangedLabels = {
  'Teto',
  'TV',
  ' TV', // Exact trailing wordmark segment; the leading space is typography.
  'TetoTV',
  'Teto TV',
  'SIMKL',
  'CC',
  'MPV',
  'API',
  'URL',
  'EN: {value1}',
  'MAL',
  'HEVC',
  'AV1',
  'HDR',
  'X-Plex-Token',
  '{value1}/s',
  '{value1} • {value2} • Jellyfin {value3}',
  '{value1} • Plex {value2}',
  '192.168.1.20:8096 or https://jellyfin.example.com',
  '192.168.1.20:32400 or https://plex.example.com',
  '重音テト © 線 / 小山乃舞世 / TWINDRILL',
};

class _Audit extends RecursiveAstVisitor<void> {
  _Audit(this.report);
  final void Function(AstNode, String, bool) report;
  void check(String name, ArgumentList arguments, AstNode node) {
    void translatedValue(Expression value) {
      if (value is StringLiteral && value.stringValue != null) {
        report(node, value.stringValue!, true);
      } else if (value is ConditionalExpression) {
        translatedValue(value.thenExpression);
        translatedValue(value.elseExpression);
      } else if (value is ParenthesizedExpression) {
        translatedValue(value.expression);
      } else if (value is SwitchExpression) {
        for (final branch in value.cases) {
          translatedValue(branch.expression);
        }
      }
    }

    // Full plural messages and branch-selected translation keys still need
    // coverage. Do not treat interpolated provider/user Text as app copy.
    if (name == 'plural') {
      for (final argument in arguments.arguments.whereType<NamedExpression>()) {
        if (const {'one', 'other'}.contains(argument.name.label.name)) {
          translatedValue(argument.expression);
        }
      }
      return;
    }
    if (name == 'tr' && arguments.arguments.isNotEmpty) {
      translatedValue(arguments.arguments.first);
      return;
    }
    // Shared pairing widgets translate app-authored labels internally. Audit
    // their literal arguments too, rather than losing coverage after reuse.
    final pairingFields = switch (name) {
      'AccountPairingScaffold' => const {'title'},
      'AccountPairingStatusPanel' => const {'title', 'body', 'actionLabel'},
      'AccountPairingDevicePanel' => const {
        'body',
        'help',
        'codeCopiedMessage',
      },
      'AccountPairingAction' || 'AccountPairingBadge' => const {'label'},
      'AccountPairingNotice' => const {'message'},
      'TetoBrowseStatus' ||
      'TetoBrowseLoading' ||
      'TetoBrowseError' => const {'title', 'message'},
      'TetoRetryButton' => const {'label'},
      'TetoDialogPanel' => const {'title', 'message'},
      'TetoPanelAction' => const {'label'},
      'LocalToolsScaffold' => const {'title'},
      'TetoConfirmationDialog' => const {
        'title',
        'message',
        'cancelLabel',
        'confirmLabel',
      },
      _ => const <String>{},
    };
    if (pairingFields.isNotEmpty) {
      for (final argument in arguments.arguments.whereType<NamedExpression>()) {
        if (pairingFields.contains(argument.name.label.name)) {
          translatedValue(argument.expression);
        }
      }
    }
    if (!{
          'tr',
          'LocalizedText',
          // Shared renderers translate these app-owned labels/messages later.
          'DesktopMenuAction',
          'aniyomiFailureMessageKey',
          'Text',
          'SelectableText',
          'SettingsBackupException',
          'TestApkDownloadException',
        }.contains(name) ||
        arguments.arguments.isEmpty) {
      return;
    }
    final first = arguments.arguments.first;
    if (first is StringLiteral && first.stringValue != null) {
      report(
        node,
        first.stringValue!,
        name != 'Text' && name != 'SelectableText',
      );
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    check(node.constructorName.type.name.lexeme, node.argumentList, node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    check(node.methodName.name, node.argumentList, node);
    super.visitMethodInvocation(node);
  }
}
