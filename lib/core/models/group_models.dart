/// 风扇群组：成员共享接管开关与统一输出（只有手动 RPM 一种模式）。
/// 一台风扇同一时间只属于一个群组。
class FanGroup {
  FanGroup({
    required this.id,
    required this.name,
    List<String>? memberIds,
    this.manualRpm,
  }) : memberIds = memberIds ?? <String>[];

  final String id;
  String name;
  List<String> memberIds;

  /// 统一目标转速。下发时各成员按自身可达区间收敛，不做额外上限限制。
  double? manualRpm;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'memberIds': memberIds,
        'manualRpm': manualRpm,
      };

  factory FanGroup.fromJson(Map<String, dynamic> json) {
    return FanGroup(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '群组',
      memberIds: (json['memberIds'] as List?)?.map((e) => e.toString()).toList() ?? <String>[],
      manualRpm: (json['manualRpm'] as num?)?.toDouble(),
    );
  }

  FanGroup copy() => FanGroup(
        id: id,
        name: name,
        memberIds: [...memberIds],
        manualRpm: manualRpm,
      );
}
