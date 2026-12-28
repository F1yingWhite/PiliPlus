// Pure-Dart helper to add `TargetPlatform.ohos` arms alongside
// `TargetPlatform.android` in exhaustive `TargetPlatform` switch statements
// and switch expressions.
//
// Used ONLY on pub-cache `material_ui` / `cupertino_ui` packages and on the
// ephemeral `.ohos_ephemeral/lib/common/widgets/flutter/` copy — NEVER on
// upstream `lib/` files.
//
// Usage:
//   dart tool/ohos_patch_target_platform.dart <file-or-dir> [<file-or-dir> ...]

import 'dart:io';

/// Finds the matching `}` for an opening `{` at [openBraceIndex], skipping
/// comments and string literals (good enough for Dart framework sources).
int _findMatchingBrace(String src, int openBraceIndex) {
  var depth = 0;
  var i = openBraceIndex;
  final n = src.length;
  while (i < n) {
    final c = src.codeUnitAt(i);
    // Line comment
    if (c == 0x2F && i + 1 < n && src.codeUnitAt(i + 1) == 0x2F) {
      i += 2;
      while (i < n && src.codeUnitAt(i) != 0x0A) {
        i++;
      }
      continue;
    }
    // Block comment
    if (c == 0x2F && i + 1 < n && src.codeUnitAt(i + 1) == 0x2A) {
      i += 2;
      while (i + 1 < n &&
          !(src.codeUnitAt(i) == 0x2A && src.codeUnitAt(i + 1) == 0x2F)) {
        i++;
      }
      i += 2;
      continue;
    }
    // Single or double quoted string (handles triple quotes and escapes)
    if (c == 0x27 || c == 0x22) {
      final quote = c;
      final isTriple =
          i + 2 < n &&
          src.codeUnitAt(i + 1) == quote &&
          src.codeUnitAt(i + 2) == quote;
      if (isTriple) {
        i += 3;
        while (i + 2 < n &&
            !(src.codeUnitAt(i) == quote &&
                src.codeUnitAt(i + 1) == quote &&
                src.codeUnitAt(i + 2) == quote)) {
          if (src.codeUnitAt(i) == 0x5C) {
            i += 2;
          } else {
            i++;
          }
        }
        i += 3;
      } else {
        i++;
        while (i < n && src.codeUnitAt(i) != quote) {
          if (src.codeUnitAt(i) == 0x5C) {
            i += 2;
          } else {
            i++;
          }
        }
        i++;
      }
      continue;
    }
    if (c == 0x7B) {
      depth++;
    } else if (c == 0x7D) {
      depth--;
      if (depth == 0) {
        return i;
      }
    }
    i++;
  }
  return -1;
}

final RegExp _switchKeywordRe = RegExp(r'\bswitch\s*\(');
final RegExp _androidStmtRe = RegExp(
  r'(^|\n)([ \t]*)case\s+TargetPlatform\.android\s*:',
);
final RegExp _androidExprOrRe = RegExp(r'\bTargetPlatform\.android(\s*\|\|)');
final RegExp _androidExprArrowRe = RegExp(r'\bTargetPlatform\.android(\s*=>)');
final RegExp _androidShortStmtRe = RegExp(
  r'(^|\n)([ \t]*)case\s+\.android\s*:',
);
final RegExp _androidShortExprOrRe = RegExp(r'(\s)\.android(\s*\|\|)');
final RegExp _androidShortExprArrowRe = RegExp(r'(\s)\.android(\s*=>)');

int _findMatchingParen(String src, int openParenIndex) {
  var depth = 0;
  var i = openParenIndex;
  final n = src.length;
  while (i < n) {
    final c = src.codeUnitAt(i);
    if (c == 0x28) {
      depth++;
    } else if (c == 0x29) {
      depth--;
      if (depth == 0) return i;
    }
    i++;
  }
  return -1;
}

/// Returns true if [body] (starting with `{` and ending with `}`) has a
/// top-level (brace-depth 1) `default:` or `_ =>` arm.
bool _hasTopLevelFallback(String body) {
  final topLevel = StringBuffer();
  var depth = 0;
  for (var i = 0; i < body.length; i++) {
    final c = body.codeUnitAt(i);
    if (c == 0x7B) {
      depth++;
      if (depth == 1) topLevel.writeCharCode(c);
    } else if (c == 0x7D) {
      if (depth == 1) topLevel.writeCharCode(c);
      depth--;
    } else if (depth == 1) {
      topLevel.writeCharCode(c);
    }
  }
  final s = topLevel.toString();
  return RegExp(r'\bdefault\s*:').hasMatch(s) ||
      RegExp(r'(^|[,{\s])_\s*=>').hasMatch(s);
}

String patchTargetPlatformSwitches(String src) {
  if (!src.contains('TargetPlatform.android') && !src.contains('.android')) {
    return src;
  }

  final out = StringBuffer();
  var cursor = 0;

  for (final match in _switchKeywordRe.allMatches(src)) {
    if (match.start < cursor) continue;
    final closeParen = _findMatchingParen(src, match.end - 1);
    if (closeParen < 0) continue;
    var openBrace = closeParen + 1;
    while (openBrace < src.length &&
        (src.codeUnitAt(openBrace) == 0x20 ||
            src.codeUnitAt(openBrace) == 0x09 ||
            src.codeUnitAt(openBrace) == 0x0A ||
            src.codeUnitAt(openBrace) == 0x0D)) {
      openBrace++;
    }
    if (openBrace >= src.length || src.codeUnitAt(openBrace) != 0x7B) continue;
    final closeBrace = _findMatchingBrace(src, openBrace);
    if (closeBrace < 0) continue;

    final body = src.substring(openBrace, closeBrace + 1);

    // Check if this switch actually switches on TargetPlatform and does NOT
    // already handle TargetPlatform.ohos / .ohos / top-level default / wildcard.
    final mentionsTargetPlatform =
        body.contains('TargetPlatform.android') &&
        body.contains('TargetPlatform.iOS');
    final mentionsShortPlatform =
        body.contains('.android') && body.contains('.iOS');
    if (!mentionsTargetPlatform && !mentionsShortPlatform) {
      continue;
    }
    if (body.contains('TargetPlatform.ohos') ||
        body.contains('.ohos') ||
        _hasTopLevelFallback(body)) {
      continue;
    }

    var patchedBody = body;
    if (mentionsTargetPlatform) {
      if (_androidStmtRe.hasMatch(patchedBody)) {
        patchedBody = patchedBody.replaceFirstMapped(
          _androidStmtRe,
          (m) =>
              '${m.group(1)}${m.group(2)}case TargetPlatform.android:\n${m.group(2)}case TargetPlatform.ohos:',
        );
      } else if (_androidExprOrRe.hasMatch(patchedBody)) {
        patchedBody = patchedBody.replaceFirstMapped(
          _androidExprOrRe,
          (m) => 'TargetPlatform.android || TargetPlatform.ohos${m.group(1)}',
        );
      } else if (_androidExprArrowRe.hasMatch(patchedBody)) {
        patchedBody = patchedBody.replaceFirstMapped(
          _androidExprArrowRe,
          (m) => 'TargetPlatform.android || TargetPlatform.ohos${m.group(1)}',
        );
      }
    } else if (mentionsShortPlatform) {
      if (_androidShortStmtRe.hasMatch(patchedBody)) {
        patchedBody = patchedBody.replaceFirstMapped(
          _androidShortStmtRe,
          (m) =>
              '${m.group(1)}${m.group(2)}case .android:\n${m.group(2)}case .ohos:',
        );
      } else if (_androidShortExprOrRe.hasMatch(patchedBody)) {
        patchedBody = patchedBody.replaceFirstMapped(
          _androidShortExprOrRe,
          (m) => '${m.group(1)}.android || .ohos${m.group(2)}',
        );
      } else if (_androidShortExprArrowRe.hasMatch(patchedBody)) {
        patchedBody = patchedBody.replaceFirstMapped(
          _androidShortExprArrowRe,
          (m) => '${m.group(1)}.android || .ohos${m.group(2)}',
        );
      }
    }

    if (patchedBody != body) {
      out
        ..write(src.substring(cursor, openBrace))
        ..write(patchedBody);
      cursor = closeBrace + 1;
    }
  }

  if (cursor == 0) return src;
  out.write(src.substring(cursor));
  return out.toString();
}

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart tool/ohos_patch_target_platform.dart <path>...',
    );
    exitCode = 2;
    return;
  }

  var modifiedCount = 0;
  for (final arg in args) {
    final type = FileSystemEntity.typeSync(arg);
    if (type == FileSystemEntityType.file && arg.endsWith('.dart')) {
      final file = File(arg);
      final original = file.readAsStringSync();
      final patched = patchTargetPlatformSwitches(original);
      if (patched != original) {
        file.writeAsStringSync(patched);
        modifiedCount++;
      }
    } else if (type == FileSystemEntityType.directory) {
      for (final entity in Directory(arg).listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          final original = entity.readAsStringSync();
          final patched = patchTargetPlatformSwitches(original);
          if (patched != original) {
            entity.writeAsStringSync(patched);
            modifiedCount++;
          }
        }
      }
    }
  }

  stdout.writeln(
    '[ohos_patch_target_platform] Updated $modifiedCount Dart file(s) with TargetPlatform.ohos arms.',
  );
}
