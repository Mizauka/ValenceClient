import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Architecture gate enforcing unidirectional layer boundaries and platform
/// bridge isolation defined in `.agents/rules/architecture.md`:
/// - `lib/engine/index.dart` only re-exports `package:valence_pkpd/valence_pkpd.dart`.
/// - `engine/`, `services/`, `i18n/` never import `state/`, `ui/`, or feature
///   `state/` / `ui/` layers.
/// - `state/` never imports `ui/` or `features/*/ui/`.
/// - `ui/` and `features/` never import `dart:io` or invoke `Platform.is*`,
///   `MethodChannel`, or `EventChannel` directly.
void main() {
  final libDir = Directory('lib');
  final libRoot = p.canonicalize(libDir.path);
  final directivePattern = RegExp(
    r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );
  final directPlatformPattern = RegExp(
    r'\bPlatform\.is[A-Z]\w*|\b(?:MethodChannel|EventChannel)\b',
  );

  List<File> listLibDartFiles() {
    expect(libDir.existsSync(), isTrue);
    return libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) {
          final path = f.path;
          return path.endsWith('.dart') && !path.endsWith('.g.dart');
        })
        .toList();
  }

  String? resolveRelativeTarget(File sourceFile, String uri) {
    if (uri.startsWith('package:valence_app/')) {
      return uri.substring('package:valence_app/'.length);
    }
    if (uri.startsWith('dart:') || uri.startsWith('package:')) {
      return null;
    }
    final resolved = p.canonicalize(p.join(sourceFile.parent.path, uri));
    if (!p.isWithin(libRoot, resolved)) return null;
    return p.posix.joinAll(p.split(p.relative(resolved, from: libRoot)));
  }

  String relPosix(File f) =>
      p.posix.joinAll(p.split(p.relative(p.canonicalize(f.path), from: libRoot)));

  group('Layer dependency & platform bridge architecture gates', () {
    test('lib/engine/ only re-exports valence_pkpd with zero business logic', () {
      final engineDir = Directory(p.join('lib', 'engine'));
      expect(engineDir.existsSync(), isTrue);
      final files = engineDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
      expect(files.length, 1, reason: 'lib/engine/ must only contain index.dart');
      expect(p.basename(files.single.path), 'index.dart');
      final nonEmptyLines = files.single
          .readAsLinesSync()
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('//'))
          .toList();
      expect(
        nonEmptyLines,
        equals(["export 'package:valence_pkpd/valence_pkpd.dart';"]),
      );
    });

    test('lower layers obey strict unidirectional dependency boundaries', () {
      final violations = <String>[];

      for (final file in listLibDartFiles()) {
        final rel = relPosix(file);
        final layer = rel.split('/').first;
        final content = file.readAsStringSync();

        for (final match in directivePattern.allMatches(content)) {
          final targetUri = match.group(1)!;
          final targetRel = resolveRelativeTarget(file, targetUri);
          if (targetRel == null) continue;
          final targetSegments = targetRel.split('/');
          final targetLayer = targetSegments.first;
          final isFeatureState =
              targetLayer == 'features' &&
              targetSegments.length >= 3 &&
              targetSegments[2] == 'state';
          final isFeatureUi =
              targetLayer == 'features' &&
              targetSegments.length >= 3 &&
              targetSegments[2] == 'ui';

          if (layer == 'engine' || layer == 'services' || layer == 'i18n') {
            if (targetLayer == 'state' ||
                targetLayer == 'ui' ||
                isFeatureState ||
                isFeatureUi) {
              violations.add('$rel -> $targetRel');
            }
          } else if (layer == 'state') {
            if (targetLayer == 'ui' || isFeatureUi) {
              violations.add('$rel -> $targetRel');
            }
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Layer boundary violation(s) found (see .agents/rules/architecture.md):\n${violations.join('\n')}',
      );
    });

    test('ui/ and features/ do not bypass PlatformBridge with dart:io or MethodChannel', () {
      final violations = <String>[];

      for (final file in listLibDartFiles()) {
        final rel = relPosix(file);
        final layer = rel.split('/').first;
        if (layer != 'ui' && layer != 'features') continue;

        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          final trimmed = line.trim();
          if (trimmed.startsWith('//') || trimmed.startsWith('*')) continue;

          if (RegExp(r'''^\s*(?:import|export)\s+['"]dart:io['"]''').hasMatch(line)) {
            violations.add('$rel:${i + 1}: direct dart:io import');
            continue;
          }
          if (directPlatformPattern.hasMatch(line)) {
            violations.add('$rel:${i + 1}: $trimmed');
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Direct platform API usage in ui/ or features/. Route through lib/services/platform_bridge.dart or window_bridge.dart:\n${violations.join('\n')}',
      );
    });
  });
}
