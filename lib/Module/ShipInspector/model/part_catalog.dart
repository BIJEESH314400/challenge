import 'package:equatable/equatable.dart';

/// Everything the info sheet needs about one selectable part.
/// A part is either a GROUP (crane, container + its doors, ...) or a single
/// node. [members] are the 3D node names to highlight when it's selected.
class PartInfo extends Equatable {
  /// Group id ("crane-1") or the node name for standalone parts.
  final String id;
  final String name;
  final String category;
  final String assembly;
  final List<String> checklist;
  final List<String> members;

  /// The raw node name the user actually tapped (or the group's main node).
  final String rawName;

  /// Short name for the floating 3D tag ("Aux. engine 1"); falls back to
  /// [name] when parts.json has no "label".
  final String? shortLabel;

  const PartInfo({
    required this.id,
    required this.name,
    required this.category,
    required this.assembly,
    required this.checklist,
    required this.members,
    required this.rawName,
    this.shortLabel,
  });

  String get tagLabel => shortLabel ?? name;

  bool get isGroup => members.length > 1;

  /// True for the separate engine-room scene's machines.
  bool get isEngineRoom => category == 'Engine Room';

  @override
  List<Object?> get props =>
      [id, name, category, assembly, checklist, members, rawName, shortLabel];
}

/// One prefix rule from parts.json, e.g.
/// { prefix: "Help", name: "Hull Fitting {n}", category, assembly, checklist }
class PartRule {
  final String prefix;
  final String nameTemplate;
  final String category;
  final String assembly;
  final String checklistKey;

  const PartRule({
    required this.prefix,
    required this.nameTemplate,
    required this.category,
    required this.assembly,
    required this.checklistKey,
  });

  factory PartRule.fromJson(Map<String, dynamic> json) => PartRule(
        prefix: json['prefix'] as String,
        nameTemplate: json['name'] as String,
        category: json['category'] as String,
        assembly: json['assembly'] as String,
        checklistKey: json['checklist'] as String,
      );
}

/// A selection group from parts.json (computed from model positions).
class PartGroup {
  final String id;
  final String name;
  final String category;
  final String assembly;
  final String checklistKey;
  final String primary;
  final List<String> members;

  const PartGroup({
    required this.id,
    required this.name,
    required this.category,
    required this.assembly,
    required this.checklistKey,
    required this.primary,
    required this.members,
  });

  factory PartGroup.fromJson(Map<String, dynamic> json) => PartGroup(
        id: json['id'] as String,
        name: json['name'] as String,
        category: json['category'] as String,
        assembly: json['assembly'] as String,
        checklistKey: json['checklist'] as String,
        primary: json['primary'] as String,
        members: (json['members'] as List).cast<String>(),
      );
}

/// Turns raw 3D node names into friendly part info.
///
/// Resolution order for a tapped node:
///   1. node belongs to a GROUP     -> the whole group (crane, container...)
///   2. RULE by longest matching prefix, with per-node OVERRIDES on top
///      ("{n}" in the name = the node's trailing number: Help017 -> 17)
///   3. nothing matches             -> raw name, "Other", default checklist
class PartCatalog {
  PartCatalog._({
    required Map<String, List<String>> checklists,
    required List<PartRule> rules,
    required Map<String, Map<String, dynamic>> overrides,
    required List<PartGroup> groups,
    required List<String> standaloneNodes,
  })  : _checklists = checklists,
        _overrides = overrides,
        _groups = groups,
        _standaloneNodes = standaloneNodes,
        // Longest prefix first, so "Red_Container_Locks" beats "Red_Container".
        _rules = [...rules]
          ..sort((a, b) => b.prefix.length.compareTo(a.prefix.length)),
        _groupByMember = {
          for (final PartGroup g in groups)
            for (final String m in g.members) m: g,
        };

  factory PartCatalog.fromJson(Map<String, dynamic> json) {
    return PartCatalog._(
      checklists: (json['checklists'] as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, (v as List).cast<String>()),
      ),
      rules: (json['rules'] as List)
          .map((e) => PartRule.fromJson(e as Map<String, dynamic>))
          .toList(),
      overrides: ((json['overrides'] as Map<String, dynamic>?) ?? {}).map(
        (k, v) => MapEntry(k, v as Map<String, dynamic>),
      ),
      groups: ((json['groups'] as List?) ?? [])
          .map((e) => PartGroup.fromJson(e as Map<String, dynamic>))
          .toList(),
      standaloneNodes:
          ((json['standaloneNodes'] as List?) ?? []).cast<String>(),
    );
  }

  static const String _fallbackCategory = 'Other';

  final Map<String, List<String>> _checklists;
  final List<PartRule> _rules;
  final Map<String, Map<String, dynamic>> _overrides;
  final List<PartGroup> _groups;
  final List<String> _standaloneNodes;
  final Map<String, PartGroup> _groupByMember;

  static final RegExp _trailingNumber = RegExp(r'(\d+)$');

  /// Info for a tapped node (group-aware: a crane bolt returns the crane).
  PartInfo resolve(String nodeName) {
    final PartGroup? group = _groupByMember[nodeName];
    if (group != null) return _fromGroup(group, rawName: nodeName);
    return _fromNode(nodeName);
  }

  /// Every selectable part (groups + standalone nodes), sorted by name.
  /// Used by the searchable part list.
  late final List<PartInfo> allParts = [
    for (final PartGroup g in _groups) _fromGroup(g, rawName: g.primary),
    for (final String n in _standaloneNodes) _fromNode(n),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// Case-insensitive search on name, category, assembly and raw name.
  List<PartInfo> search(String query) {
    final String q = query.trim().toLowerCase();
    if (q.isEmpty) return allParts;
    return allParts
        .where((p) =>
            p.name.toLowerCase().contains(q) ||
            p.category.toLowerCase().contains(q) ||
            p.assembly.toLowerCase().contains(q) ||
            p.rawName.toLowerCase().contains(q))
        .toList();
  }

  /// Distinct categories, for filter chips.
  late final List<String> categories =
      allParts.map((p) => p.category).toSet().toList()..sort();

  // ---------------------------------------------------------------- helpers

  PartInfo _fromGroup(PartGroup g, {required String rawName}) => PartInfo(
        id: g.id,
        name: g.name,
        category: g.category,
        assembly: g.assembly,
        checklist: _checklist(g.checklistKey),
        members: g.members,
        rawName: rawName,
      );

  PartInfo _fromNode(String node) {
    final PartRule? rule = _ruleFor(node);
    final Map<String, dynamic> o = _overrides[node] ?? const {};

    final String name = o['name'] as String? ??
        (rule != null ? _fillNumber(rule.nameTemplate, node) : node);

    return PartInfo(
      id: node,
      name: name,
      category: o['category'] as String? ?? rule?.category ?? _fallbackCategory,
      assembly: o['assembly'] as String? ?? rule?.assembly ?? 'Ship',
      checklist: _checklist(o['checklist'] as String? ?? rule?.checklistKey),
      members: [node],
      rawName: node,
      shortLabel: o['label'] as String?,
    );
  }

  PartRule? _ruleFor(String node) {
    for (final PartRule r in _rules) {
      if (node.startsWith(r.prefix)) return r; // sorted: longest first
    }
    return null;
  }

  /// "Hull Fitting {n}" + "Help017" -> "Hull Fitting 17".
  /// No trailing number -> "{n}" is dropped ("Hull Fitting").
  String _fillNumber(String template, String node) {
    final Match? m = _trailingNumber.firstMatch(node);
    final String n = m == null ? '' : int.parse(m.group(1)!).toString();
    return template.replaceAll('{n}', n).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  List<String> _checklist(String? key) =>
      _checklists[key] ?? _checklists['default'] ?? const [];
}
