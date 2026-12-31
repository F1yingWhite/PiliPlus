import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/user/danmaku_rule_adapter.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_adapter.dart';
import 'package:PiliPlus/utils/accounts/account_type_adapter.dart';
import 'package:PiliPlus/utils/accounts/cookie_jar_adapter.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/set_int_adapter.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

abstract final class GStorage {
  static late final Box<UserInfoData> userInfo;
  static Box<dynamic>? _historyWord;
  static Future<Box<dynamic>?>? _historyWordInitFuture;
  static _DeferredBox<dynamic>? _deferredHistoryWord;
  static late final Box<dynamic> localCache;
  static late final Box<dynamic> setting;
  static Box<dynamic>? _video;
  static Future<Box<dynamic>?>? _videoInitFuture;
  static _DeferredBox<dynamic>? _deferredVideo;
  static Box<int>? _watchProgress;
  static Future<Box<int>?>? _watchProgressInitFuture;
  static _DeferredBox<int>? _deferredWatchProgress;
  static Box<Uint8List>? reply;
  static Future<Box<Uint8List>?>? _replyInitFuture;
  static bool _closed = false;
  static int _storageGen = 0;

  static bool get isHistoryWordReady => _historyWord != null;

  static Box<dynamic> get historyWord =>
      _historyWord ??
      (_deferredHistoryWord ??= _DeferredBox<dynamic>(
        'historyWord',
        ensureHistoryWordBox,
      ));

  static Box<dynamic> get video =>
      _video ??
      (_deferredVideo ??= _DeferredBox<dynamic>(
        'video',
        ensureVideoBox,
      ));

  static set video(Box<dynamic> box) {
    _video = box;
    _videoInitFuture = null;
    _deferredVideo?.bind(box);
  }

  static Box<int> get watchProgress =>
      _watchProgress ??
      (_deferredWatchProgress ??= _DeferredBox<int>(
        'watchProgress',
        ensureWatchProgressBox,
      ));

  static Future<void> init() async {
    _storageGen++;
    _closed = false;
    Hive.init(path.join(appSupportDirPath, 'hive'));
    regAdapter();

    await Future.wait([
      // 登录用户信息
      Hive.openBox<UserInfoData>(
        'userInfo',
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 2;
        },
      ).then((res) => userInfo = res),
      // 本地缓存
      Hive.openBox(
        'localCache',
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 4;
        },
      ).then((res) => localCache = res),
      // 设置
      Hive.openBox('setting').then((res) => setting = res),
      Accounts.init(),
    ]);

    for (final account in Accounts.account.values) {
      account.cookieJar.setBuvid3();
    }
  }

  /// Lazily opens the search history box after first frame so it does not add
  /// Hive I/O before `runApp()`.
  static Future<Box<dynamic>?> ensureHistoryWordBox() {
    if (_historyWord != null || _closed) {
      return Future.value(_historyWord);
    }
    final existing = _historyWordInitFuture;
    if (existing != null) {
      return existing;
    }
    final gen = _storageGen;
    late final Future<Box<dynamic>?> future;
    future =
        Hive.openBox(
          'historyWord',
          compactionStrategy: (int entries, int deletedEntries) {
            return deletedEntries > 10;
          },
        ).then<Box<dynamic>?>((box) async {
          if (gen != _storageGen || _closed || _historyWord != null) {
            if (!identical(_historyWord, box)) {
              await box.close();
            }
            return (gen != _storageGen || _closed) ? null : _historyWord;
          }
          await _deferredHistoryWord?.attach(box);
          if (gen != _storageGen || _closed || _historyWord != null) {
            if (!identical(_historyWord, box)) {
              await box.close();
            }
            return (gen != _storageGen || _closed) ? null : _historyWord;
          }
          _historyWord = box;
          return box;
        }).catchError((Object _) => null).whenComplete(() {
          if (identical(_historyWordInitFuture, future)) {
            _historyWordInitFuture = null;
          }
        });
    return _historyWordInitFuture = future;
  }

  /// Lazily opens the offline watch progress box after first frame so it does
  /// not add Hive I/O before `runApp()`.
  static Future<Box<int>?> ensureWatchProgressBox() {
    if (_watchProgress != null || _closed) {
      return Future.value(_watchProgress);
    }
    final existing = _watchProgressInitFuture;
    if (existing != null) {
      return existing;
    }
    final gen = _storageGen;
    late final Future<Box<int>?> future;
    future =
        Hive.openBox<int>(
          'watchProgress',
          keyComparator: _intStrDescKeyComparator,
          compactionStrategy: (entries, deletedEntries) {
            return deletedEntries > 4;
          },
        ).then<Box<int>?>((box) async {
          if (gen != _storageGen || _closed || _watchProgress != null) {
            if (!identical(_watchProgress, box)) {
              await box.close();
            }
            return (gen != _storageGen || _closed) ? null : _watchProgress;
          }
          await _deferredWatchProgress?.attach(box);
          if (gen != _storageGen || _closed || _watchProgress != null) {
            if (!identical(_watchProgress, box)) {
              await box.close();
            }
            return (gen != _storageGen || _closed) ? null : _watchProgress;
          }
          _watchProgress = box;
          return box;
        }).catchError((Object _) => null).whenComplete(() {
          if (identical(_watchProgressInitFuture, future)) {
            _watchProgressInitFuture = null;
          }
        });
    return _watchProgressInitFuture = future;
  }

  /// Lazily opens the reply history box after first frame so it does not add a
  /// sequential Hive open before `runApp()`.
  static Future<Box<Uint8List>?> ensureReplyBox() {
    if (reply != null || _closed || !Pref.saveReply) {
      return Future.value(reply);
    }
    final existing = _replyInitFuture;
    if (existing != null) {
      return existing;
    }
    final gen = _storageGen;
    late final Future<Box<Uint8List>?> future;
    future =
        Hive.openBox<Uint8List>(
          'reply',
          keyComparator: _intStrDescKeyComparator,
          compactionStrategy: (entries, deletedEntries) {
            return deletedEntries > 10;
          },
        ).then<Box<Uint8List>?>((box) async {
          if (gen != _storageGen || _closed || reply != null) {
            if (!identical(reply, box)) {
              await box.close();
            }
            return (gen != _storageGen || _closed) ? null : reply;
          }
          reply = box;
          return box;
        }).catchError((Object _) => null).whenComplete(() {
          if (identical(_replyInitFuture, future)) {
            _replyInitFuture = null;
          }
        });
    return _replyInitFuture = future;
  }

  /// Lazily opens the video settings box after first frame so it does not add
  /// Hive I/O before `runApp()`.
  static Future<Box<dynamic>?> ensureVideoBox() {
    if (_video != null || _closed) {
      return Future.value(_video);
    }
    final existing = _videoInitFuture;
    if (existing != null) {
      return existing;
    }
    final gen = _storageGen;
    late final Future<Box<dynamic>?> future;
    future =
        Hive.openBox('video').then<Box<dynamic>?>((box) async {
          if (gen != _storageGen || _closed || _video != null) {
            if (!identical(_video, box)) {
              await box.close();
            }
            return (gen != _storageGen || _closed) ? null : _video;
          }
          await _deferredVideo?.attach(box);
          if (gen != _storageGen || _closed || _video != null) {
            if (!identical(_video, box)) {
              await box.close();
            }
            return (gen != _storageGen || _closed) ? null : _video;
          }
          _video = box;
          return box;
        }).catchError((Object _) => null).whenComplete(() {
          if (identical(_videoInitFuture, future)) {
            _videoInitFuture = null;
          }
        });
    return _videoInitFuture = future;
  }

  /// Opens non-critical Hive boxes concurrently after the first frame settles.
  static Future<void> ensureDeferredBoxes() {
    return Future.wait<Object?>([
      ensureHistoryWordBox(),
      ensureVideoBox(),
      ensureWatchProgressBox(),
      ensureReplyBox(),
    ]);
  }

  /// Runs account token expiry checks after `Request()` and `AccountManager`
  /// are initialized and the first frame has been rendered.
  static void refreshAccountTokens() {
    for (final account in Accounts.account.values) {
      account.refreshTokenIfNeeded();
    }
  }

  static String exportAllSettings() {
    return Utils.jsonEncoder.convert({
      setting.name: setting.toMap(),
      video.name: video.toMap(),
    });
  }

  static Future<void> importAllSettings(String data) {
    final decoded = jsonDecode(data);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid settings format');
    }
    return importAllJsonSettings(decoded);
  }

  static Future<List<void>> importAllJsonSettings(
    Map<String, dynamic> map,
  ) {
    final settingJson = map[setting.name];
    final videoJson = map[video.name];
    return Future.wait([
      if (settingJson is Map)
        setting.clear().then((_) => setting.putAll(settingJson)),
      if (videoJson is Map)
        video.clear().then((_) => video.putAll(videoJson)),
    ]);
  }

  static void regAdapter() {
    Hive
      ..registerAdapter(OwnerAdapter())
      ..registerAdapter(UserInfoDataAdapter())
      ..registerAdapter(LevelInfoAdapter())
      ..registerAdapter(BiliCookieJarAdapter())
      ..registerAdapter(LoginAccountAdapter())
      ..registerAdapter(AccountTypeAdapter())
      ..registerAdapter(SetIntAdapter())
      ..registerAdapter(RuleFilterAdapter());
  }

  static Future<List<void>> compact() {
    return Future.wait([
      userInfo.compact(),
      ?_historyWord?.compact(),
      localCache.compact(),
      setting.compact(),
      ?_video?.compact(),
      Accounts.account.compact(),
      ?_watchProgress?.compact(),
      ?reply?.compact(),
    ]);
  }

  static Future<List<void>> close() {
    _storageGen++;
    _closed = true;
    final historyWordBox = _historyWord;
    final videoBox = _video;
    final watchProgressBox = _watchProgress;
    final replyBox = reply;
    _historyWord = null;
    _historyWordInitFuture = null;
    _deferredHistoryWord = null;
    _video = null;
    _videoInitFuture = null;
    _deferredVideo = null;
    _watchProgress = null;
    _watchProgressInitFuture = null;
    _deferredWatchProgress = null;
    reply = null;
    _replyInitFuture = null;
    return Future.wait([
      userInfo.close(),
      ?historyWordBox?.close(),
      localCache.close(),
      setting.close(),
      ?videoBox?.close(),
      Accounts.account.close(),
      ?watchProgressBox?.close(),
      ?replyBox?.close(),
    ]);
  }

  static Future<List<void>> clear() {
    return Future.wait([
      userInfo.clear(),
      _historyWord != null
          ? _historyWord!.clear()
          : ensureHistoryWordBox().then((box) => box?.clear()),
      localCache.clear(),
      setting.clear(),
      _video != null
          ? _video!.clear()
          : ensureVideoBox().then((box) => box?.clear()),
      Accounts.clear(),
      _watchProgress != null
          ? _watchProgress!.clear()
          : ensureWatchProgressBox().then((box) => box?.clear()),
      reply != null
          ? reply!.clear()
          : ensureReplyBox().then((box) => box?.clear()),
    ]);
  }

  static int _intStrDescKeyComparator(dynamic k1, dynamic k2) {
    if (k1 is int) {
      if (k2 is int) {
        return k2.compareTo(k1);
      } else {
        return -1;
      }
    } else if (k2 is String) {
      final lenCompare = k2.length.compareTo((k1 as String).length);
      if (lenCompare == 0) {
        return k2.compareTo(k1);
      } else {
        return lenCompare;
      }
    } else {
      return 1;
    }
  }
}

/// Crash-free [Box] proxy used only during the brief window before a deferred
/// Hive box finishes opening after the first frame. Once attached, every call
/// delegates directly to the real [Box].
final class _DeferredBox<E> implements Box<E> {
  _DeferredBox(this.name, this._ensureBox);

  @override
  final String name;

  final Future<Box<E>?> Function() _ensureBox;
  Box<E>? _box;
  bool _cleared = false;
  int _clearGen = 0;
  final Map<dynamic, E> _staged = <dynamic, E>{};
  final Set<dynamic> _deleted = <dynamic>{};

  bool get isAttached => _box != null;

  void bind(Box<E> box) {
    _box = box;
    _cleared = false;
    _clearGen++;
    _staged.clear();
    _deleted.clear();
  }

  Future<void> attach(Box<E> box) async {
    if (_box != null && !identical(_box, box)) {
      return;
    }
    if (!box.isOpen) {
      _box ??= box;
      _cleared = false;
      _staged.clear();
      _deleted.clear();
      return;
    }
    while (box.isOpen &&
        (_box == null || identical(_box, box)) &&
        (_cleared || _staged.isNotEmpty || _deleted.isNotEmpty)) {
      if (_cleared) {
        _cleared = false;
        await box.clear();
        continue;
      }
      final gen = _clearGen;
      if (_deleted.isNotEmpty) {
        final deletedKeys = Set<dynamic>.of(_deleted);
        await box.deleteAll(deletedKeys);
        if (_clearGen != gen) {
          continue;
        }
        for (final key in deletedKeys) {
          if (!_staged.containsKey(key)) {
            _deleted.remove(key);
          }
        }
      }
      if (_cleared) {
        continue;
      }
      if (_staged.isNotEmpty) {
        final stagedEntries = Map<dynamic, E>.of(_staged);
        await box.putAll(stagedEntries);
        if (_clearGen != gen) {
          continue;
        }
        for (final entry in stagedEntries.entries) {
          if (_staged.containsKey(entry.key) &&
              (identical(_staged[entry.key], entry.value) ||
                  _staged[entry.key] == entry.value)) {
            _staged.remove(entry.key);
          }
        }
      }
    }
    _box ??= box;
  }

  @override
  bool get isOpen => _box?.isOpen ?? true;

  @override
  String? get path => _box?.path;

  @override
  bool get lazy => _box?.lazy ?? false;

  @override
  Iterable<dynamic> get keys {
    final box = _box;
    if (box != null) return box.keys;
    _ensureBox();
    return _staged.keys;
  }

  @override
  Iterable<E> get values {
    final box = _box;
    if (box != null) return box.values;
    _ensureBox();
    return _staged.values;
  }

  @override
  Iterable<E> valuesBetween({dynamic startKey, dynamic endKey}) {
    final box = _box;
    if (box != null) {
      return box.valuesBetween(startKey: startKey, endKey: endKey);
    }
    _ensureBox();
    return const Iterable.empty();
  }

  @override
  int get length => _box?.length ?? _staged.length;

  @override
  bool get isEmpty => _box?.isEmpty ?? _staged.isEmpty;

  @override
  bool get isNotEmpty => _box?.isNotEmpty ?? _staged.isNotEmpty;

  @override
  dynamic keyAt(int index) {
    final box = _box;
    if (box != null) return box.keyAt(index);
    _ensureBox();
    return index >= 0 && index < _staged.length
        ? _staged.keys.elementAt(index)
        : null;
  }

  @override
  E? get(dynamic key, {E? defaultValue}) {
    if (_deleted.contains(key)) return defaultValue;
    if (_staged.containsKey(key)) return _staged[key];
    final box = _box;
    if (box != null) return box.get(key, defaultValue: defaultValue);
    _ensureBox();
    return defaultValue;
  }

  @override
  E? getAt(int index) {
    final box = _box;
    if (box != null) return box.getAt(index);
    _ensureBox();
    return index >= 0 && index < _staged.length
        ? _staged.values.elementAt(index)
        : null;
  }

  @override
  Map<dynamic, E> toMap() {
    final box = _box;
    if (box != null) return box.toMap();
    _ensureBox();
    return Map<dynamic, E>.of(_staged);
  }

  @override
  Stream<BoxEvent> watch({dynamic key}) {
    final box = _box;
    if (box != null) return box.watch(key: key);
    _ensureBox();
    return const Stream<BoxEvent>.empty();
  }

  @override
  bool containsKey(dynamic key) {
    if (_deleted.contains(key)) return false;
    if (_staged.containsKey(key)) return true;
    final box = _box;
    if (box != null) return box.containsKey(key);
    _ensureBox();
    return false;
  }

  @override
  Future<void> put(dynamic key, E value) async {
    final box = _box;
    if (box != null) return box.put(key, value);
    _staged[key] = value;
    _deleted.remove(key);
    await _ensureBox();
  }

  @override
  Future<void> putAt(int index, E value) async {
    final box = _box ?? await _ensureBox();
    if (box != null && box.isOpen) {
      await box.putAt(index, value);
    }
  }

  @override
  Future<void> putAll(Map<dynamic, E> entries) async {
    final box = _box;
    if (box != null) return box.putAll(entries);
    _staged.addAll(entries);
    _deleted.removeAll(entries.keys);
    await _ensureBox();
  }

  @override
  Future<int> add(E value) async {
    final box = _box ?? await _ensureBox();
    if (box != null && box.isOpen) {
      return box.add(value);
    }
    return 0;
  }

  @override
  Future<Iterable<int>> addAll(Iterable<E> values) async {
    final box = _box ?? await _ensureBox();
    if (box != null && box.isOpen) {
      return box.addAll(values);
    }
    return const Iterable<int>.empty();
  }

  @override
  Future<void> delete(dynamic key) async {
    final box = _box;
    if (box != null) return box.delete(key);
    _staged.remove(key);
    _deleted.add(key);
    await _ensureBox();
  }

  @override
  Future<void> deleteAt(int index) async {
    final box = _box ?? await _ensureBox();
    if (box != null && box.isOpen) {
      await box.deleteAt(index);
    }
  }

  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    final box = _box;
    if (box != null) return box.deleteAll(keys);
    final keyList = keys.toList(growable: false);
    for (final key in keyList) {
      _staged.remove(key);
      _deleted.add(key);
    }
    await _ensureBox();
  }

  @override
  Future<void> compact() async {
    final box = _box;
    if (box != null && box.isOpen) {
      await box.compact();
    }
  }

  @override
  Future<int> clear() async {
    final box = _box;
    if (box != null) return box.clear();
    final count = _staged.length;
    _cleared = true;
    _clearGen++;
    _staged.clear();
    _deleted.clear();
    await _ensureBox();
    return count;
  }

  @override
  Future<void> close() async {
    final box = _box;
    if (box != null && box.isOpen) {
      await box.close();
    }
  }

  @override
  Future<void> deleteFromDisk() async {
    final box = _box;
    if (box != null) {
      await box.deleteFromDisk();
    } else {
      await Hive.deleteBoxFromDisk(name);
    }
  }

  @override
  Future<void> flush() async {
    final box = _box;
    if (box != null && box.isOpen) {
      await box.flush();
    }
  }
}
