import 'dart:convert';
import 'dart:io' show InternetAddress, Platform;
import 'dart:ui';

import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:jni/jni.dart';

abstract final class PiliAndroidHelper {
  static bool get isPipAvailable => AndroidHelper.isPipAvailable;

  static final ValueNotifier<bool> pipModeNotifier = ValueNotifier<bool>(false);
  static bool _pipListenerInitialized = false;

  static void initPipModeListener() {
    if (!Platform.isAndroid || _pipListenerInitialized) return;
    _pipListenerInitialized = true;
    pipModeNotifier.value = AndroidHelper.isPipMode;
    final func = Runnable.implement(
      $Runnable(
        run: () {
          pipModeNotifier.value = AndroidHelper.isPipMode;
        },
      ),
    );
    AndroidHelper$ToDart.onPictureInPictureModeChanged = func;
    func.release();
  }

  static void biliSendCommAntifraud(
    int action,
    int oid,
    int type,
    int rpId,
    int root,
    int parent,
    int ctime,
    String commentText,
    List pictures,
    String sourceId,
    int uid,
    String cookie,
  ) {
    final encodedPictures = pictures.isEmpty ? null : jsonEncode(pictures);
    JString? jCommentText;
    JString? jSourceId;
    JString? jCookie;
    JString? jPictures;

    try {
      jCommentText = commentText.toJString();
      jSourceId = sourceId.toJString();
      jCookie = cookie.toJString();
      jPictures = encodedPictures?.toJString();
      AndroidHelper.biliSendCommAntifraud(
        action,
        oid,
        type,
        rpId,
        root,
        parent,
        ctime,
        jCommentText,
        jPictures,
        jSourceId,
        uid,
        jCookie,
      );
    } finally {
      jCommentText?.release();
      jSourceId?.release();
      jCookie?.release();
      jPictures?.release();
    }
  }

  static bool openMusic(String title, String? artist, String? album) {
    final jTitle = title.toJString();
    final jArtist = artist?.toJString();
    final jAlbum = album?.toJString();
    try {
      return AndroidHelper.openMusic(jTitle, jArtist, jAlbum);
    } finally {
      jTitle.release();
      jArtist?.release();
      jAlbum?.release();
    }
  }

  @pragma('vm:prefer-inline')
  static void enterPip(
    int width,
    int height, {
    required bool autoEnter,
    required bool isLive,
    required bool isPlaying,
  }) {
    final engineId = PlatformDispatcher.instance.engineId;
    if (engineId == null) return;
    AndroidHelper.enterPip(
      engineId,
      width,
      height,
      autoEnter,
      isLive,
      isPlaying,
    );
  }

  @pragma('vm:prefer-inline')
  static void updatePipAspectRatio(int width, int height) {
    final engineId = PlatformDispatcher.instance.engineId;
    if (engineId == null) return;
    AndroidHelper.updatePipAspectRatio(engineId, width, height);
  }

  @pragma('vm:prefer-inline')
  static void disableAutoEnterPip() {
    final engineId = PlatformDispatcher.instance.engineId;
    if (engineId == null) return;
    AndroidHelper.disableAutoEnterPip(engineId);
  }

  static (int, int)? maxScreenSize() {
    final jIArr = AndroidHelper.maxScreenSize();
    if (jIArr != null) {
      try {
        return (jIArr[0], jIArr[1]);
      } finally {
        jIArr.release();
      }
    }
    return null;
  }

  static void createShortcut(String id, String uri, String label, String path) {
    final jId = id.toJString();
    final jUri = uri.toJString();
    final jLabel = label.toJString();
    final jPath = path.toJString();
    try {
      AndroidHelper.createShortcut(jId, jUri, jLabel, jPath);
    } finally {
      jId.release();
      jUri.release();
      jLabel.release();
      jPath.release();
    }
  }

  static bool _isIpLiteral(String host) {
    final unwrapped = host.startsWith('[') && host.endsWith(']')
        ? host.substring(1, host.length - 1)
        : host;
    return InternetAddress.tryParse(unwrapped) != null;
  }

  static Set<String> _domainCandidates(String url, String? domain) {
    if (domain != null && domain.isNotEmpty) {
      final normalized = domain.toLowerCase();
      if (normalized.startsWith('*.') ||
          _isIpLiteral(normalized) ||
          !normalized.contains('.')) {
        return {normalized};
      }
      return {normalized, '*.$normalized'};
    }
    final rawHost = Uri.tryParse(url)?.host.toLowerCase();
    if (rawHost == null || rawHost.isEmpty) {
      return const {};
    }
    final host = rawHost.endsWith('.')
        ? rawHost.substring(0, rawHost.length - 1)
        : rawHost;
    if (host.isEmpty) {
      return const {};
    }
    if (_isIpLiteral(host) || !host.contains('.')) {
      return {host};
    }
    final candidates = <String>{host};
    final parts = host.split('.').where((p) => p.isNotEmpty).toList();
    if (parts.length == 2) {
      final registrable = '${parts[0]}.${parts[1]}';
      candidates
        ..add(registrable)
        ..add('*.$registrable');
    } else if (parts.length >= 3) {
      final suffix3 =
          '${parts[parts.length - 3]}.${parts[parts.length - 2]}.${parts.last}';
      final suffix2 = '${parts[parts.length - 2]}.${parts.last}';
      candidates
        ..add(suffix3)
        ..add('*.$suffix3')
        ..add(suffix2)
        ..add('*.$suffix2');
    }
    return candidates;
  }

  static bool _isAnyDomainVerified(Iterable<String> domains) {
    for (final candidate in domains) {
      JString? jDomain;
      try {
        jDomain = candidate.toJString();
        if (AndroidHelper.isDomainVerified(jDomain)) {
          return true;
        }
      } finally {
        jDomain?.release();
      }
    }
    return false;
  }

  static bool openUrl(String url, {String? domain}) {
    if (!Platform.isAndroid) {
      PageUtils.launchURL(url);
      return true;
    }
    JString? jUrl;
    JString? jStr;
    try {
      final isVerified =
          DeviceUtils.sdkInt >= 31 &&
          _isAnyDomainVerified(_domainCandidates(url, domain));
      final useDirectOpen = DeviceUtils.sdkInt < 31 || isVerified;
      if (useDirectOpen) {
        jUrl = url.toJString();
        jStr = AndroidHelper.openUrl(jUrl);
        if (jStr != null) {
          if (isVerified) {
            final err = jStr.toDartString();
            SmartDialog.showToast(
              err == 'package not found' ? '未找到可打开此链接的外部应用' : err,
            );
            return false;
          }
          PageUtils.launchURL(url);
          return false;
        }
        return true;
      } else {
        PageUtils.launchURL(url);
        return true;
      }
    } finally {
      jStr?.release();
      jUrl?.release();
    }
  }
}
