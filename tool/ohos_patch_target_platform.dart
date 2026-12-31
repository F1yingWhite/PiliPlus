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

bool _isIdentChar(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c == 0x5F ||
    c == 0x24;

/// If [src] at [i] begins a line comment, block comment, or string literal
/// (single, double, triple-quoted, or raw), returns the index immediately
/// after it; otherwise returns [i].
int _skipCommentOrString(String src, int i) {
  final n = src.length;
  if (i >= n) return i;
  final c = src.codeUnitAt(i);

  // Line comment
  if (c == 0x2F && i + 1 < n && src.codeUnitAt(i + 1) == 0x2F) {
    i += 2;
    while (i < n && src.codeUnitAt(i) != 0x0A) {
      i++;
    }
    return i;
  }

  // Block comment
  if (c == 0x2F && i + 1 < n && src.codeUnitAt(i + 1) == 0x2A) {
    i += 2;
    while (i + 1 < n &&
        !(src.codeUnitAt(i) == 0x2A && src.codeUnitAt(i + 1) == 0x2F)) {
      i++;
    }
    return i + 2 <= n ? i + 2 : n;
  }

  // Optional raw string prefix `r`
  var isRaw = false;
  var quoteIdx = i;
  if (c == 0x72 &&
      i + 1 < n &&
      (src.codeUnitAt(i + 1) == 0x27 || src.codeUnitAt(i + 1) == 0x22) &&
      (i == 0 || !_isIdentChar(src.codeUnitAt(i - 1)))) {
    isRaw = true;
    quoteIdx = i + 1;
  }

  // Single or double quoted string (handles triple quotes and escapes)
  final quote = src.codeUnitAt(quoteIdx);
  if (quote == 0x27 || quote == 0x22) {
    final isTriple =
        quoteIdx + 2 < n &&
        src.codeUnitAt(quoteIdx + 1) == quote &&
        src.codeUnitAt(quoteIdx + 2) == quote;
    if (isTriple) {
      var j = quoteIdx + 3;
      while (j + 2 < n &&
          !(src.codeUnitAt(j) == quote &&
              src.codeUnitAt(j + 1) == quote &&
              src.codeUnitAt(j + 2) == quote)) {
        if (!isRaw && src.codeUnitAt(j) == 0x5C) {
          j += 2;
        } else {
          j++;
        }
      }
      return j + 3 <= n ? j + 3 : n;
    } else {
      var j = quoteIdx + 1;
      while (j < n && src.codeUnitAt(j) != quote) {
        if (!isRaw && src.codeUnitAt(j) == 0x5C) {
          j += 2;
        } else {
          j++;
        }
      }
      return j + 1 <= n ? j + 1 : n;
    }
  }

  return i;
}

int _findMatchingDelimiter(
  String src,
  int openIndex,
  int openCode,
  int closeCode,
) {
  var depth = 0;
  var i = openIndex;
  final n = src.length;
  while (i < n) {
    final skipped = _skipCommentOrString(src, i);
    if (skipped != i) {
      i = skipped;
      continue;
    }
    final c = src.codeUnitAt(i);
    if (c == openCode) {
      depth++;
    } else if (c == closeCode) {
      depth--;
      if (depth == 0) {
        return i;
      }
    }
    i++;
  }
  return -1;
}

/// Finds the matching `}` for an opening `{` at [openBraceIndex], skipping
/// comments and string literals (good enough for Dart framework sources).
int _findMatchingBrace(String src, int openBraceIndex) =>
    _findMatchingDelimiter(src, openBraceIndex, 0x7B, 0x7D);

final RegExp _switchKeywordRe = RegExp(r'\bswitch\s*\(');
final RegExp _androidStmtRe = RegExp(
  r'(^|\n)([ \t]*)case\s+TargetPlatform\.android\s*:',
);
final RegExp _androidCaseOrEndRe = RegExp(
  r'(\|\|\s*TargetPlatform\.android)(\s*:)',
);
final RegExp _androidExprOrRe = RegExp(r'\bTargetPlatform\.android(\s*\|\|)');
final RegExp _androidExprArrowRe = RegExp(r'\bTargetPlatform\.android(\s*=>)');
final RegExp _androidShortStmtRe = RegExp(
  r'(^|\n)([ \t]*)case\s+\.android\s*:',
);
final RegExp _androidShortCaseOrEndRe = RegExp(r'(\|\|\s*\.android)(\s*:)');
final RegExp _androidShortExprOrRe = RegExp(r'(\s)\.android(\s*\|\|)');
final RegExp _androidShortExprArrowRe = RegExp(r'(\s)\.android(\s*=>)');

int _findMatchingParen(String src, int openParenIndex) =>
    _findMatchingDelimiter(src, openParenIndex, 0x28, 0x29);

/// Extracts only brace-depth 1 tokens of [body] (starting with `{` and ending
/// with `}`), replacing comments and string literals with whitespace.
String _extractTopLevelBody(String body) {
  final topLevel = StringBuffer();
  var depth = 0;
  var i = 0;
  final n = body.length;
  while (i < n) {
    final skipped = _skipCommentOrString(body, i);
    if (skipped != i) {
      if (depth == 1) {
        topLevel.writeCharCode(0x20);
      }
      i = skipped;
      continue;
    }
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
    i++;
  }
  return topLevel.toString();
}

/// Returns true if [body] (starting with `{` and ending with `}`) has a
/// top-level (brace-depth 1) `default:` or `_ =>` arm.
bool _hasTopLevelFallback(String body) {
  final s = _extractTopLevelBody(body);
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
    final topLevel = _extractTopLevelBody(body);

    // Check if this switch actually switches on TargetPlatform at top-level
    // (brace-depth 1) and does NOT already handle TargetPlatform.ohos / .ohos /
    // top-level default / wildcard.
    final mentionsTargetPlatform =
        topLevel.contains('TargetPlatform.android') &&
        topLevel.contains('TargetPlatform.iOS');
    final mentionsShortPlatform =
        topLevel.contains('.android') && topLevel.contains('.iOS');
    if (!mentionsTargetPlatform && !mentionsShortPlatform) {
      continue;
    }
    if (topLevel.contains('TargetPlatform.ohos') ||
        topLevel.contains('.ohos') ||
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
      } else if (_androidCaseOrEndRe.hasMatch(patchedBody)) {
        patchedBody = patchedBody.replaceFirstMapped(
          _androidCaseOrEndRe,
          (m) => '${m.group(1)} || TargetPlatform.ohos${m.group(2)}',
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
      } else if (_androidShortCaseOrEndRe.hasMatch(patchedBody)) {
        patchedBody = patchedBody.replaceFirstMapped(
          _androidShortCaseOrEndRe,
          (m) => '${m.group(1)} || .ohos${m.group(2)}',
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
