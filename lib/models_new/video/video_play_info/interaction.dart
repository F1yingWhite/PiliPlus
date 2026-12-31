import 'package:PiliPlus/utils/parse_int.dart';

class Interaction {
  HistoryNode? historyNode;
  int? graphVersion;

  Interaction({
    this.historyNode,
    this.graphVersion,
  });

  factory Interaction.fromJson(Map<String, dynamic> json) => Interaction(
    historyNode: json["history_node"] is Map<String, dynamic>
        ? HistoryNode.fromJson(json["history_node"] as Map<String, dynamic>)
        : null,
    graphVersion: safeToInt(json["graph_version"]),
  );
}

class HistoryNode {
  int? nodeId;
  String? title;
  int? cid;

  HistoryNode({
    this.nodeId,
    this.title,
    this.cid,
  });

  factory HistoryNode.fromJson(Map<String, dynamic> json) => HistoryNode(
    nodeId: safeToInt(json["node_id"]),
    title: json["title"] is String ? json["title"] as String : null,
    cid: safeToInt(json["cid"]),
  );
}
