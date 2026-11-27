import 'package:flutter/material.dart';

import '../../../../Widgets/state_views.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../model/part_catalog.dart';
import 'part_category_icon.dart';

/// What the user chose in the info sheet.
enum PartSheetAction { recordInspection, addFinding }

class PartSheetResult {
  final PartSheetAction action;

  /// Checklist item text -> ticked (passed on to the inspection record).
  final Map<String, bool> checklist;

  const PartSheetResult(this.action, this.checklist);
}

/// Part info sheet (brief req. 4): friendly name, category, parent assembly,
/// raw node name, checklist (>= 3 items), Findings tab, and actions.
///
/// [ticks] is owned by the caller so ticks survive closing/reopening the
/// sheet for the same part; the sheet edits it in place.
class PartInfoSheet extends StatefulWidget {
  const PartInfoSheet({
    super.key,
    required this.part,
    required this.ticks,
    this.openFindings = 0,
  });

  final PartInfo part;
  final Set<String> ticks;
  final int openFindings;

  static Future<PartSheetResult?> show(
    BuildContext context, {
    required PartInfo part,
    required Set<String> ticks,
    int openFindings = 0,
  }) {
    return showModalBottomSheet<PartSheetResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      // Light dim only, so the highlighted part stays visible above.
      barrierColor: Colors.black26,
      builder: (_) => PartInfoSheet(
        part: part,
        ticks: ticks,
        openFindings: openFindings,
      ),
    );
  }

  @override
  State<PartInfoSheet> createState() => _PartInfoSheetState();
}

class _PartInfoSheetState extends State<PartInfoSheet> {
  int _tab = 0; // 0 = Checklist, 1 = Findings

  PartSheetResult _result(PartSheetAction action) => PartSheetResult(action, {
        for (final String item in widget.part.checklist)
          item: widget.ticks.contains(item),
      });

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final PartInfo part = widget.part;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.62,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---------------------------------------------------------- header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        part.name,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (widget.openFindings > 0)
                      _OpenPill(count: widget.openFindings),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  part.assembly,
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.marinePrimary
                            : AppColors.roleChipLight,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(partCategoryIcon(part.category),
                              size: 15,
                              color: isDark ? Colors.white : AppColors.marinePrimary),
                          const SizedBox(width: 6),
                          Text(
                            part.category,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : AppColors.marinePrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Raw 3D node name (e.g. Upper_Crane_Part) for traceability.
                    Expanded(
                      child: Text(
                        part.rawName,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // ---------------------------------------------------------- tabs
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _TabButton(
                  label: 'Checklist',
                  selected: _tab == 0,
                  onTap: () => setState(() => _tab = 0),
                ),
                _TabButton(
                  label: 'Findings (${widget.openFindings})',
                  selected: _tab == 1,
                  onTap: () => setState(() => _tab = 1),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outline),

          // ---------------------------------------------------------- content
          Flexible(
            child: _tab == 0
                ? ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    itemCount: part.checklist.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final String item = part.checklist[i];
                      return _ChecklistTile(
                        text: item,
                        checked: widget.ticks.contains(item),
                        onChanged: (v) => setState(() {
                          v ? widget.ticks.add(item) : widget.ticks.remove(item);
                        }),
                      );
                    },
                  )
                : ListView(
                    shrinkWrap: true,
                    children: const [
                      // Filled by the Findings module (next step).
                      EmptyStateView(
                        icon: Icons.flag_outlined,
                        title: 'No findings yet',
                        message: 'Use "Add Finding" to report a defect on this part.',
                      ),
                    ],
                  ),
          ),

          // ---------------------------------------------------------- actions
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('add_finding_button'),
                      onPressed: () => Navigator.pop(
                          context, _result(PartSheetAction.addFinding)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.primary,
                        side: BorderSide(color: scheme.outline),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                      icon: const Icon(Icons.outlined_flag_rounded, size: 18),
                      label: const Text('Add Finding'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton(
                      key: const Key('record_inspection_button'),
                      onPressed: () => Navigator.pop(
                          context, _result(PartSheetAction.recordInspection)),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text('Record Inspection'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OpenPill extends StatelessWidget {
  const _OpenPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.fail,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.circle, size: 8, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            '$count open',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? scheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChecklistTile extends StatelessWidget {
  const _ChecklistTile({
    required this.text,
    required this.checked,
    required this.onChanged,
  });

  final String text;
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final BorderRadius radius = BorderRadius.circular(6);
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: scheme.outline),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: () => onChanged(!checked),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Checkbox(
                value: checked,
                onChanged: (v) => onChanged(v ?? false),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    text,
                    style: TextStyle(fontSize: 13.5, color: scheme.onSurface),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}
