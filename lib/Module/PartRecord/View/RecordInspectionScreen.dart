import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/utils/appColor/appColor.dart';
import '../../../core/utils/date_format.dart';
import '../../ShipInspector/model/part_catalog.dart';
import '../bloc/record_inspection_cubit.dart';
import '../bloc/record_inspection_state.dart';
import 'widgets/evidence_photo_card.dart';
import 'widgets/status_selector.dart';

/// Record Inspection (brief req. 7): Pass / Fail / Needs Attention, a note
/// and a photo, saved locally with the inspector's name and the time.
/// Returns `true` to the caller when a record was saved.
class RecordInspectionScreen extends StatelessWidget {
  const RecordInspectionScreen({
    super.key,
    required this.part,
    this.checklist = const {},
    this.cubit,
  });

  final PartInfo part;
  final Map<String, bool> checklist;

  /// Optional injected cubit (tests).
  final RecordInspectionCubit? cubit;

  static Future<bool?> open(
    BuildContext context,
    PartInfo part,
    Map<String, bool> checklist,
  ) {
    return Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => RecordInspectionScreen(part: part, checklist: checklist),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          cubit ?? RecordInspectionCubit(part: part, checklist: checklist),
      child: const _RecordView(),
    );
  }
}

class _RecordView extends StatefulWidget {
  const _RecordView();

  @override
  State<_RecordView> createState() => _RecordViewState();
}

class _RecordViewState extends State<_RecordView> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _onSaved() async {
    // Let the user see the "saved" banner, then go back.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final RecordInspectionCubit cubit = context.read<RecordInspectionCubit>();
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return BlocConsumer<RecordInspectionCubit, RecordInspectionState>(
      listenWhen: (p, c) =>
          (p.saved == null && c.saved != null) ||
          (c.message != null && c.message != p.message),
      listener: (context, state) {
        if (state.message != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.message!)));
          cubit.messageShown();
        }
        if (state.saved != null) _onSaved();
      },
      builder: (context, state) {
        final bool locked = state.isSaving || state.saved != null;
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cubit.part.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  '${cubit.part.assembly} • Record Inspection',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const _SectionTitle('Inspection Result'),
              StatusSelector(
                selected: state.status,
                errorText: state.statusError,
                onSelected: locked ? (_) {} : cubit.selectStatus,
              ),
              const SizedBox(height: 20),
              if (state.checklist.isNotEmpty) ...[
                _ChecklistCard(
                  items: state.checklist,
                  checked: state.checkedCount,
                  onToggle: locked ? null : cubit.toggleCheck,
                ),
                const SizedBox(height: 20),
              ],
              const _SectionTitle('Inspection Notes'),
              TextField(
                key: const Key('note_field'),
                controller: _note,
                enabled: !locked,
                minLines: 4,
                maxLines: 8,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: cubit.updateNote,
                decoration: InputDecoration(
                  hintText: 'Describe the condition, damage or action taken…',
                  errorText: state.noteError,
                ),
              ),
              const SizedBox(height: 12),
              EvidencePhotoCard(
                photoPath: state.photoPath,
                busy: state.isPickingPhoto,
                onPick: locked ? (_) {} : cubit.pickPhoto,
                onRemove: locked ? () {} : cubit.removePhoto,
              ),
              const SizedBox(height: 14),
              _InspectorLine(
                name: cubit.inspector?.name ?? 'Unknown inspector',
                time: state.saved?.createdAt ?? cubit.now,
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.saved != null) ...[
                  const _SavedBanner(),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  height: 50,
                  child: FilledButton(
                    key: const Key('save_record_button'),
                    onPressed: locked ? null : cubit.save,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6)),
                      textStyle: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    child: state.isSaving
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: scheme.onPrimary,
                            ),
                          )
                        : Text(state.saved != null ? 'Saved' : 'Save Record'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The checklist ticked on the part's info sheet, shown here so the
/// inspector can see (and still change) what will be saved with the record.
class _ChecklistCard extends StatelessWidget {
  const _ChecklistCard({
    required this.items,
    required this.checked,
    required this.onToggle,
  });

  final Map<String, bool> items;
  final int checked;
  final ValueChanged<String>? onToggle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool all = checked == items.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('Checklist')),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                key: const Key('checklist_count'),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: (all ? AppColors.pass : scheme.primary).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$checked/${items.length} checked',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: all ? AppColors.pass : scheme.primary,
                  ),
                ),
              ),
            ),
          ],
        ),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: scheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final MapEntry<String, bool> e in items.entries) ...[
                if (e.key != items.keys.first)
                  Divider(height: 1, color: scheme.outlineVariant),
                InkWell(
                  onTap: onToggle == null ? null : () => onToggle!(e.key),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Checkbox(
                            value: e.value,
                            onChanged: onToggle == null ? null : (_) => onToggle!(e.key),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                e.key,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

/// "Inspector: Arjun Menon, 27 Nov 2026, 10:42" (saved with the record).
class _InspectorLine extends StatelessWidget {
  const _InspectorLine({required this.name, required this.time});

  final String name;
  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.outline.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Icon(Icons.badge_outlined, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Inspector: $name, ${AppDateFormat.dateTime(time)}',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SavedBanner extends StatelessWidget {
  const _SavedBanner();

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('saved_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.marineDark,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.darkBorder),
        ),
        child: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: AppColors.pass, size: 20),
            SizedBox(width: 10),
            Text(
              'Inspection record saved',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}
