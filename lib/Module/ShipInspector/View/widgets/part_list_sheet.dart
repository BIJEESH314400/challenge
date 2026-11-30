import 'package:flutter/material.dart';

import '../../../../widgets/state_views.dart';
import '../../model/part_catalog.dart';
import 'part_category_icon.dart';

/// Searchable part list (brief req. 6). Returns the picked part, which the
/// screen then selects and zooms to exactly like a tap.
class PartListSheet extends StatefulWidget {
  const PartListSheet({super.key, required this.catalog, this.selectedId, this.engineRoom = false});

  final PartCatalog catalog;
  final String? selectedId;
  final bool engineRoom;

  static Future<PartInfo?> show(
    BuildContext context,
    PartCatalog catalog, {
    String? selectedId,
    bool engineRoom = false,
  }) {
    return showModalBottomSheet<PartInfo>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => PartListSheet(
        catalog: catalog,
        selectedId: selectedId,
        engineRoom: engineRoom,
      ),
    );
  }

  @override
  State<PartListSheet> createState() => _PartListSheetState();
}

class _PartListSheetState extends State<PartListSheet> {
  final TextEditingController _search = TextEditingController();
  String? _category; // null = All

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<PartInfo> get _results => widget.catalog
      .search(_search.text)
      .where((p) => p.isEngineRoom == widget.engineRoom)
      .where((p) => _category == null || p.category == _category)
      .toList();

  List<String> get _categories {
    final Set<String> set = widget.catalog.allParts
        .where((p) => p.isEngineRoom == widget.engineRoom)
        .map((p) => p.category)
        .toSet();
    final List<String> list = set.toList()..sort();
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<PartInfo> results = _results;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                const Text(
                  'Part list',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 8),
                Text(
                  '${results.length}',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('part_search_field'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search parts, e.g. crane, lifeboat, Help017',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                _chip('All', null),
                for (final String c in _categories) _chip(c, c),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: results.isEmpty
                ? ListView(
                    controller: scrollController,
                    children: [
                      EmptyStateView(
                        icon: Icons.search_off_rounded,
                        title: 'No parts match "${_search.text.trim()}"',
                        message: 'Try another name or clear the filters.',
                      ),
                    ],
                  )
                : ListView.builder(
                    controller: scrollController,
                    // Last item stays above Android's navigation bar.
                    padding: EdgeInsets.only(
                      bottom: 8 + MediaQuery.viewPaddingOf(context).bottom,
                    ),
                    itemCount: results.length,
                    itemBuilder: (context, i) {
                      final PartInfo p = results[i];
                      final bool isSelected = p.id == widget.selectedId;
                      return ListTile(
                        minVerticalPadding: 10,
                        selected: isSelected,
                        leading: Icon(partCategoryIcon(p.category)),
                        title: Text(p.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${p.category} • ${p.assembly}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.center_focus_strong_outlined),
                        onTap: () => Navigator.pop(context, p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: _category == value,
        onSelected: (_) => setState(() => _category = value),
      ),
    );
  }
}
