import 'dart:math' as math;

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Content, Member, MemberV2, MemberV2_Basic, ReplyInfo;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter/foundation.dart' show immutable;

/// Maximum visual indentation depth before deeper nested replies cap their
/// horizontal indent (ported from `PILI_THREAD_MAX_VISUAL_DEPTH`).
const int kHarmonyReplyMaxVisualDepth = 10;

/// Flat list sort mode when viewing sub-replies outside DFS tree mode.
enum HarmonyReplySortMode {
  /// Default chronological / API order (`0` in `ReplyTree.ets`).
  time,

  /// Descending by like count, breaking ties by `(ctime, id)` (`1` in `ReplyTree.ets`).
  hot,
}

/// Tree geometry and collapse metadata for a single node in a DFS reply tree.
///
/// Faithfully ports `ReplyTreeMeta` from `biliharmony/entry/src/main/ets/common/ReplyTree.ets`
/// with explicit `ancestorHasNext` and `visualDepth` accessors for crisp
/// `CustomPainter` guide rendering.
@immutable
class HarmonyReplyTreeMeta {
  const HarmonyReplyTreeMeta({
    this.depth = 1,
    this.treeDepth = 0,
    this.visualDepth = 0,
    this.parentRpid = 0,
    this.guides = const <bool>[],
    this.hasChildren = false,
    this.collapsed = false,
    this.collapsedCount = 0,
    this.totalDescendants = 0,
    this.suppressedReason = '',
  });

  /// 1-based depth (direct reply to root floor is `1`).
  final int depth;

  /// 0-based tree depth (direct reply to root floor is `0`).
  final int treeDepth;

  /// Depth capped to `maxDepth` for horizontal indentation & guide columns.
  final int visualDepth;

  /// Parent reply id (`0` or `rootRpid` denotes a top-level sub-reply).
  final int parentRpid;

  /// Per-level vertical rail continuation flags from root-most column to this
  /// node's own column; the last entry belongs to this node (`hasNextSibling`).
  final List<bool> guides;

  /// Whether this node has one or more child replies in the tree.
  final bool hasChildren;

  /// Whether this node's subtree is currently collapsed.
  final bool collapsed;

  /// Number of hidden descendant replies when [collapsed] is `true` (`0` when expanded).
  final int collapsedCount;

  /// Total descendants under this node (excluding self), regardless of collapse state.
  final int totalDescendants;

  /// Reason a parent node is suppressed (`''`, `'deleted'`, or `'blocked'`).
  final String suppressedReason;

  /// Whether each ancestor column (`0 ..< guides.length - 1`) continues down to
  /// a subsequent sibling below this row.
  List<bool> get ancestorHasNext =>
      guides.length > 1 ? guides.sublist(0, guides.length - 1) : const <bool>[];

  /// Whether this node has a following sibling at the same tree level.
  bool get hasNextSibling => guides.isNotEmpty && guides.last;

  /// True when this node is a synthesized deleted-parent placeholder.
  bool get isDeletedPlaceholder => suppressedReason == 'deleted';

  /// True when this node is either deleted or blocked.
  bool get isSuppressed => suppressedReason.isNotEmpty;
}

/// Convenience pairing of a [ReplyInfo] with its computed [HarmonyReplyTreeMeta].
@immutable
class HarmonyReplyTreeNode {
  const HarmonyReplyTreeNode({required this.reply, required this.meta});

  final ReplyInfo reply;
  final HarmonyReplyTreeMeta meta;
}

/// Immutable DFS projection of a sub-reply thread (ported from `ReplyTreeSnapshot`).
@immutable
class HarmonyReplyTreeSnapshot {
  const HarmonyReplyTreeSnapshot({
    this.visible = const <ReplyInfo>[],
    this.names = const <int, String>{},
    this.meta = const <int, HarmonyReplyTreeMeta>{},
    this.nodes = const <HarmonyReplyTreeNode>[],
    this.byRpid = const <int, ReplyInfo>{},
  });

  /// Visible replies in DFS pre-order (collapsed subtrees omitted).
  final List<ReplyInfo> visible;

  /// Resolved author display names indexed by `rpid` (including placeholders).
  final Map<int, String> names;

  /// Tree metadata indexed by `rpid` (includes hidden descendants for ancestor lookups).
  final Map<int, HarmonyReplyTreeMeta> meta;

  /// Visible rows paired with their [HarmonyReplyTreeMeta].
  final List<HarmonyReplyTreeNode> nodes;

  /// All known replies in this tree indexed by `rpid` (including synthesized parents).
  final Map<int, ReplyInfo> byRpid;

  /// Returns metadata for [rpid], or a default top-level [HarmonyReplyTreeMeta].
  HarmonyReplyTreeMeta metaOf(int rpid) =>
      meta[rpid] ?? const HarmonyReplyTreeMeta();

  /// Returns the resolved parent author name for [reply], or `''` if [reply]
  /// directly replies to [rootRpid].
  String parentNameOf(ReplyInfo reply, {required int rootRpid}) {
    final nodeMeta = meta[reply.id.toInt()];
    final parentId = nodeMeta != null && nodeMeta.parentRpid > 0
        ? nodeMeta.parentRpid
        : reply.parent.toInt();
    if (parentId <= 0 || parentId == rootRpid) {
      return '';
    }
    return names[parentId] ?? '';
  }
}

/// Pure-Dart DFS reply tree builder and query helpers ported from
/// `biliharmony/entry/src/main/ets/common/ReplyTree.ets` for PiliPlus's gRPC
/// [ReplyInfo] model.
abstract final class HarmonyReplyTree {
  static final RegExp _mentionPrefixRegex = RegExp(r'^回复\s*@([^:\s：]+)');

  /// Extracts the best available display name from a PiliPlus [ReplyInfo].
  static String authorNameOf(ReplyInfo reply) {
    if (reply.memberV2.basic.name.isNotEmpty) {
      return reply.memberV2.basic.name;
    }
    return reply.member.name;
  }

  /// Deterministic sibling comparator: `ctime` ascending, tie-broken by `id` ascending.
  static int compareReplyOrder(ReplyInfo a, ReplyInfo b) {
    final ctimeCmp = a.ctime.compareTo(b.ctime);
    if (ctimeCmp != 0) return ctimeCmp;
    return a.id.compareTo(b.id);
  }

  /// Builds a complete DFS pre-order reply tree snapshot from a flat [replies] list:
  /// 1. Deduplicates by `id`, skips invalid ids and the root reply itself;
  /// 2. Optionally synthesizes missing/deleted parent and dialog anchor nodes
  ///    so conversation chains never fracture;
  /// 3. Sorts sibling buckets by `(ctime, id)` ascending;
  /// 4. Applies [collapsedRpids], tracks exact `collapsedCount` and
  ///    `totalDescendants`, caps visual indentation at [maxDepth], and safely
  ///    recovers any cyclic or orphan subtrees as top-level nodes.
  static HarmonyReplyTreeSnapshot build({
    required int rootRpid,
    required List<ReplyInfo> replies,
    Set<int> collapsedRpids = const <int>{},
    bool synthesizeDeleted = true,
    int maxDepth = kHarmonyReplyMaxVisualDepth,
    Map<int, ReplyInfo> removedReplies = const <int, ReplyInfo>{},
  }) {
    final effectiveMaxDepth = math.max(1, maxDepth);
    final seen = <int>{};
    final unique = <ReplyInfo>[];
    final names = <int, String>{};
    final byRpid = <int, ReplyInfo>{};

    for (final item in replies) {
      final rpid = item.id.toInt();
      if (rpid <= 0 || rpid == rootRpid || !seen.add(rpid)) continue;
      unique.add(item);
      byRpid[rpid] = item;
      final uname = authorNameOf(item);
      if (uname.isNotEmpty) {
        names[rpid] = uname;
      }
    }

    final children = <int, List<ReplyInfo>>{};
    final suppressed = <int, String>{};

    if (synthesizeDeleted) {
      final toSynthDialogs = <int>{};
      final toSynthParents = <int>{};

      for (final item in unique) {
        final rpid = item.id.toInt();
        final rawParent = item.parent.toInt();
        final parentId = rawParent > 0 && rawParent != rpid
            ? rawParent
            : rootRpid;
        _addChildBucket(children, parentId, item);

        final dialogId = item.dialog.toInt();
        if (dialogId > 0 &&
            dialogId != rpid &&
            dialogId != rootRpid &&
            !seen.contains(dialogId)) {
          final removedDialog = removedReplies[dialogId];
          if (removedDialog != null) {
            _addChildBucket(children, rootRpid, removedDialog);
            seen.add(dialogId);
            byRpid[dialogId] = removedDialog;
            suppressed[dialogId] = 'blocked';
            final removedName = authorNameOf(removedDialog);
            if (removedName.isNotEmpty) {
              names[dialogId] = removedName;
            }
          } else {
            toSynthDialogs.add(dialogId);
          }
        }

        if (parentId != rootRpid && !seen.contains(parentId)) {
          var cursor = parentId;
          var guard = 0;
          while (cursor > 0 &&
              cursor != rootRpid &&
              !seen.contains(cursor) &&
              guard < 256) {
            guard++;
            final removedAnc = removedReplies[cursor];
            if (removedAnc == null) {
              toSynthParents.add(cursor);
              break;
            }
            final ancParent = removedAnc.parent.toInt();
            final bucketParent = ancParent > 0 && ancParent != cursor
                ? ancParent
                : rootRpid;
            _addChildBucket(children, bucketParent, removedAnc);
            seen.add(cursor);
            byRpid[cursor] = removedAnc;
            suppressed[cursor] = 'blocked';
            final ancName = authorNameOf(removedAnc);
            if (ancName.isNotEmpty) {
              names[cursor] = ancName;
            }
            cursor = bucketParent;
          }
        }
      }

      final deferred = <int>[];
      for (final dialogId in toSynthDialogs) {
        toSynthParents.remove(dialogId);
        if (seen.contains(dialogId)) continue;
        final kids = children[dialogId];
        if (kids != null && kids.isNotEmpty) {
          final synth = _synthesizeDeletedParent(
            rpid: dialogId,
            rootRpid: rootRpid,
            kids: kids,
            seen: seen,
            needAnchor: false,
          );
          _addChildBucket(children, synth.parent.toInt(), synth);
          seen.add(dialogId);
          byRpid[dialogId] = synth;
          suppressed[dialogId] = 'deleted';
          names[dialogId] = authorNameOf(synth);
        } else {
          seen.add(dialogId);
          deferred.add(dialogId);
        }
      }

      for (final parentId in toSynthParents) {
        if (seen.contains(parentId)) continue;
        final kids = children[parentId];
        if (kids == null || kids.isEmpty) continue;
        final synth = _synthesizeDeletedParent(
          rpid: parentId,
          rootRpid: rootRpid,
          kids: kids,
          seen: seen,
          needAnchor: true,
        );
        _addChildBucket(children, synth.parent.toInt(), synth);
        seen.add(parentId);
        byRpid[parentId] = synth;
        suppressed[parentId] = 'deleted';
        names[parentId] = authorNameOf(synth);
      }

      for (final dialogId in deferred) {
        final kids = children[dialogId];
        if (kids == null || kids.isEmpty) continue;
        final synth = _synthesizeDeletedParent(
          rpid: dialogId,
          rootRpid: rootRpid,
          kids: kids,
          seen: seen,
          needAnchor: false,
        );
        _addChildBucket(children, synth.parent.toInt(), synth);
        byRpid[dialogId] = synth;
        suppressed[dialogId] = 'deleted';
        names[dialogId] = authorNameOf(synth);
      }
    } else {
      for (final item in unique) {
        final rpid = item.id.toInt();
        var parent = item.parent.toInt();
        if (parent <= 0 ||
            parent == rpid ||
            (!seen.contains(parent) && parent != rootRpid)) {
          final dialog = item.dialog.toInt();
          parent = dialog > 0 && dialog != rpid && seen.contains(dialog)
              ? dialog
              : rootRpid;
        }
        _addChildBucket(children, parent, item);
      }
    }

    final visible = <ReplyInfo>[];
    final meta = <int, HarmonyReplyTreeMeta>{};
    final visited = <int>{};

    _walkReplies(
      parentRpid: rootRpid,
      depth: 1,
      ancestorGuides: const <bool>[],
      children: children,
      collapsed: collapsedRpids,
      suppressed: suppressed,
      visible: visible,
      meta: meta,
      visited: visited,
      isVisible: true,
      maxDepth: effectiveMaxDepth,
    );

    // Cycle or broken-chain orphans must never be dropped; attach them as
    // top-level rows and walk their subtrees cleanly.
    for (final item in unique) {
      final rpid = item.id.toInt();
      if (visited.contains(rpid)) continue;
      visited.add(rpid);
      final kids = children[rpid];
      final hasChildren = kids != null && kids.isNotEmpty;
      final isCollapsed = hasChildren && collapsedRpids.contains(rpid);
      const guides = <bool>[false];

      visible.add(item);
      final childCount = hasChildren
          ? _walkReplies(
              parentRpid: rpid,
              depth: 2,
              ancestorGuides: guides,
              children: children,
              collapsed: collapsedRpids,
              suppressed: suppressed,
              visible: visible,
              meta: meta,
              visited: visited,
              isVisible: !isCollapsed,
              maxDepth: effectiveMaxDepth,
            )
          : 0;

      meta[rpid] = HarmonyReplyTreeMeta(
        depth: 1,
        treeDepth: 0,
        visualDepth: 0,
        parentRpid: rootRpid,
        guides: guides,
        hasChildren: hasChildren,
        collapsed: isCollapsed,
        collapsedCount: isCollapsed ? childCount : 0,
        totalDescendants: childCount,
        suppressedReason: suppressed[rpid] ?? '',
      );
    }

    final nodes = <HarmonyReplyTreeNode>[
      for (final reply in visible)
        HarmonyReplyTreeNode(
          reply: reply,
          meta: meta[reply.id.toInt()] ?? const HarmonyReplyTreeMeta(),
        ),
    ];

    return HarmonyReplyTreeSnapshot(
      visible: List<ReplyInfo>.unmodifiable(visible),
      names: Map<int, String>.unmodifiable(names),
      meta: Map<int, HarmonyReplyTreeMeta>.unmodifiable(meta),
      nodes: List<HarmonyReplyTreeNode>.unmodifiable(nodes),
      byRpid: Map<int, ReplyInfo>.unmodifiable(byRpid),
    );
  }

  /// Returns a new [Set] with [rpid] collapsed or expanded.
  static Set<int> toggleCollapsed(Set<int> collapsedRpids, int rpid) {
    final next = Set<int>.of(collapsedRpids);
    if (!next.remove(rpid)) {
      next.add(rpid);
    }
    return next;
  }

  /// Extracts all replies belonging to [dialogRpid] sorted chronologically
  /// (ported from `buildDialogueReplies` in `ReplyTree.ets`).
  static List<ReplyInfo> buildDialogueReplies({
    required int rootRpid,
    required int dialogRpid,
    required List<ReplyInfo> replies,
  }) {
    if (dialogRpid <= 0) return const <ReplyInfo>[];
    final seen = <int>{};
    final out = <ReplyInfo>[];
    for (final item in replies) {
      final rpid = item.id.toInt();
      if (rpid <= 0 || rpid == rootRpid || seen.contains(rpid)) continue;
      if (item.dialog.toInt() == dialogRpid || rpid == dialogRpid) {
        seen.add(rpid);
        out.add(item);
      }
    }
    out.sort(compareReplyOrder);
    return out;
  }

  /// Deduplicates and sorts flat sub-replies (ported from `sortFlatReplies`).
  static List<ReplyInfo> sortFlatReplies(
    List<ReplyInfo> replies, {
    HarmonyReplySortMode sortMode = HarmonyReplySortMode.time,
  }) {
    final seen = <int>{};
    final list = <ReplyInfo>[];
    for (final item in replies) {
      final rpid = item.id.toInt();
      if (rpid <= 0 || !seen.add(rpid)) continue;
      list.add(item);
    }
    if (sortMode == HarmonyReplySortMode.hot) {
      list.sort((ReplyInfo a, ReplyInfo b) {
        final likeCmp = b.like.compareTo(a.like);
        if (likeCmp != 0) return likeCmp;
        return compareReplyOrder(a, b);
      });
    }
    return list;
  }

  /// Searches backward from [currentIndex] in [visible] for the direct parent
  /// reply's row index (ported from `findParentIndexInVisible`). Returns `-1`
  /// when the parent is the root floor or not currently visible.
  static int findParentIndexInVisible(
    List<ReplyInfo> visible,
    int currentIndex, {
    Map<int, HarmonyReplyTreeMeta>? metaMap,
  }) {
    if (currentIndex <= 0 || currentIndex >= visible.length) return -1;
    final current = visible[currentIndex];
    final currentRpid = current.id.toInt();
    final meta = metaMap?[currentRpid];
    final targetParent = meta != null && meta.parentRpid > 0
        ? meta.parentRpid
        : current.parent.toInt();
    if (targetParent <= 0) return -1;
    for (var i = currentIndex - 1; i >= 0; i--) {
      if (visible[i].id.toInt() == targetParent) {
        return i;
      }
    }
    return -1;
  }

  /// Extracts the ancestor chain for [targetRpid], ordered from root-most
  /// ancestor down to [targetRpid] (or its immediate parent when [includeSelf]
  /// is `false`). Guards against cycles.
  static List<ReplyInfo> extractAncestorChain({
    required int targetRpid,
    required List<ReplyInfo> replies,
    ReplyInfo? rootReply,
    HarmonyReplyTreeSnapshot? snapshot,
    bool includeSelf = true,
    bool includeRoot = true,
  }) {
    if (targetRpid <= 0) return const <ReplyInfo>[];

    final lookup = <int, ReplyInfo>{};
    if (snapshot != null) {
      lookup.addAll(snapshot.byRpid);
    }
    for (final item in replies) {
      lookup.putIfAbsent(item.id.toInt(), () => item);
    }
    final rootRpid = rootReply?.id.toInt() ?? 0;
    if (rootReply != null && rootRpid > 0) {
      lookup.putIfAbsent(rootRpid, () => rootReply);
    }

    final start = lookup[targetRpid];
    if (start == null) return const <ReplyInfo>[];

    final reversedChain = <ReplyInfo>[];
    final visited = <int>{};
    var cursor = start;

    while (true) {
      final cursorId = cursor.id.toInt();
      if (!visited.add(cursorId)) break;
      if (includeSelf || cursorId != targetRpid) {
        reversedChain.add(cursor);
      }
      if (rootRpid > 0 && cursorId == rootRpid) break;

      final metaParent = snapshot?.meta[cursorId]?.parentRpid ?? 0;
      final nextParentId = metaParent > 0 ? metaParent : cursor.parent.toInt();
      if (nextParentId <= 0 || nextParentId == cursorId) break;

      final parentReply = lookup[nextParentId];
      if (parentReply == null) break;
      if (rootRpid > 0 && nextParentId == rootRpid && !includeRoot) break;
      cursor = parentReply;
    }

    if (includeRoot &&
        rootReply != null &&
        rootRpid > 0 &&
        (reversedChain.isEmpty || reversedChain.last.id.toInt() != rootRpid)) {
      reversedChain.add(rootReply);
    }

    return reversedChain.reversed.toList(growable: false);
  }

  static void _addChildBucket(
    Map<int, List<ReplyInfo>> children,
    int parentId,
    ReplyInfo item,
  ) {
    (children[parentId] ??= <ReplyInfo>[]).add(item);
  }

  static int _walkReplies({
    required int parentRpid,
    required int depth,
    required List<bool> ancestorGuides,
    required Map<int, List<ReplyInfo>> children,
    required Set<int> collapsed,
    required Map<int, String> suppressed,
    required List<ReplyInfo> visible,
    required Map<int, HarmonyReplyTreeMeta> meta,
    required Set<int> visited,
    required bool isVisible,
    required int maxDepth,
  }) {
    final siblings = children[parentRpid];
    if (siblings == null || siblings.isEmpty) return 0;
    siblings.sort(compareReplyOrder);

    var totalSubtree = 0;
    for (var i = 0; i < siblings.length; i++) {
      final item = siblings[i];
      final rpid = item.id.toInt();
      if (!visited.add(rpid)) continue;

      final hasNext = i < siblings.length - 1;
      final descendants = children[rpid];
      final hasChildren = descendants != null && descendants.isNotEmpty;
      final isCollapsed = hasChildren && collapsed.contains(rpid);
      final treeDepth = math.max(0, depth - 1);
      final visualDepth = math.min(maxDepth, treeDepth);
      final guides = List<bool>.unmodifiable(<bool>[
        ...ancestorGuides,
        hasNext,
      ]);

      if (isVisible) {
        visible.add(item);
      }

      final childVisible = isVisible && !isCollapsed;
      final childCount = hasChildren
          ? _walkReplies(
              parentRpid: rpid,
              depth: depth + 1,
              ancestorGuides: guides,
              children: children,
              collapsed: collapsed,
              suppressed: suppressed,
              visible: visible,
              meta: meta,
              visited: visited,
              isVisible: childVisible,
              maxDepth: maxDepth,
            )
          : 0;

      meta[rpid] = HarmonyReplyTreeMeta(
        depth: depth,
        treeDepth: treeDepth,
        visualDepth: visualDepth,
        parentRpid: parentRpid,
        guides: guides,
        hasChildren: hasChildren,
        collapsed: isCollapsed,
        collapsedCount: isCollapsed ? childCount : 0,
        totalDescendants: childCount,
        suppressedReason: suppressed[rpid] ?? '',
      );

      totalSubtree += 1 + childCount;
    }
    return totalSubtree;
  }

  /// Extracts a missing parent's author name & mid from its child replies.
  static (String name, Int64 mid) _extractMentionedParent(
    List<ReplyInfo> kids,
  ) {
    for (final kid in kids) {
      if (kid.hasParentReplyMember() &&
          kid.parentReplyMember.name.trim().isNotEmpty) {
        return (kid.parentReplyMember.name.trim(), kid.parentReplyMember.mid);
      }
      final match = _mentionPrefixRegex.firstMatch(kid.content.message);
      final extracted = match?.group(1)?.trim() ?? '';
      if (extracted.isNotEmpty) {
        return (extracted, Int64.ZERO);
      }
    }
    return ('已删除评论', Int64.ZERO);
  }

  static ReplyInfo _synthesizeDeletedParent({
    required int rpid,
    required int rootRpid,
    required List<ReplyInfo> kids,
    required Set<int> seen,
    required bool needAnchor,
  }) {
    var minCtime = Int64.MAX_VALUE;
    var anchor = 0;
    var oid = Int64.ZERO;
    var type = Int64.ONE;

    for (final kid in kids) {
      if (oid == Int64.ZERO && kid.oid > Int64.ZERO) {
        oid = kid.oid;
      }
      if (kid.type > Int64.ZERO) {
        type = kid.type;
      }
      if (kid.ctime > Int64.ZERO && kid.ctime < minCtime) {
        minCtime = kid.ctime;
      }
      if (needAnchor && anchor == 0) {
        final d = kid.dialog.toInt();
        if (d > 0 && d != rpid && seen.contains(d)) {
          anchor = d;
        }
      }
    }

    final (parentName, parentMid) = _extractMentionedParent(kids);
    final resolvedCtime = minCtime == Int64.MAX_VALUE
        ? Int64.ZERO
        : (minCtime > Int64.ONE ? minCtime - Int64.ONE : Int64.ZERO);

    return ReplyInfo(
      id: Int64(rpid),
      oid: oid,
      type: type,
      mid: parentMid,
      root: Int64(rootRpid),
      parent: Int64(anchor > 0 ? anchor : rootRpid),
      dialog: Int64(anchor > 0 ? anchor : rpid),
      ctime: resolvedCtime,
      content: Content(message: '已删除'),
      member: Member(mid: parentMid, name: parentName),
      memberV2: MemberV2(
        basic: MemberV2_Basic(mid: parentMid, name: parentName),
      ),
    );
  }
}
