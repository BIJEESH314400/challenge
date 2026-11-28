import 'package:challenge/Module/PartRecord/View/widgets/evidence_photo_card.dart';
import 'package:flutter/material.dart';

import '../../../../core/network/results.dart';
import '../../../../core/services/photo_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../../ShipInspector/model/part_catalog.dart';
import '../../Repository/findings_repository.dart';
import '../../model/finding_record.dart';

/// Modal dialog for reporting and persisting a new [FindingRecord].
///
/// Supports either a pre-selected [part] or picking from [availableParts]
/// via a dropdown when [part] is null.
class AddFindingDialog extends StatefulWidget {
  const AddFindingDialog({
    super.key,
    this.part,
    this.availableParts,
    this.repository,
    this.photoService,
    this.session,
  });

  final PartInfo? part;
  final List<PartInfo>? availableParts;
  final FindingsRepository? repository;
  final PhotoService? photoService;
  final SessionService? session;

  static Future<FindingRecord?> show(
    BuildContext context, {
    PartInfo? part,
    List<PartInfo>? availableParts,
    FindingsRepository? repository,
    PhotoService? photoService,
    SessionService? session,
  }) {
    return showDialog<FindingRecord>(
      context: context,
      builder: (_) => AddFindingDialog(
        part: part,
        availableParts: availableParts,
        repository: repository,
        photoService: photoService,
        session: session,
      ),
    );
  }

  @override
  State<AddFindingDialog> createState() => _AddFindingDialogState();
}

class _AddFindingDialogState extends State<AddFindingDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _descriptionController = TextEditingController();

  PartInfo? _selectedPart;
  FindingSeverity _severity = FindingSeverity.medium;
  String? _photoPath;
  bool _pickingPhoto = false;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedPart = widget.part ??
        (widget.availableParts != null && widget.availableParts!.length == 1
            ? widget.availableParts!.first
            : null);
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  PhotoService? get _photoService {
    if (widget.photoService != null) return widget.photoService;
    return getIt.isRegistered<PhotoService>() ? getIt<PhotoService>() : null;
  }

  FindingsRepository? get _repository {
    if (widget.repository != null) return widget.repository;
    return getIt.isRegistered<FindingsRepository>()
        ? getIt<FindingsRepository>()
        : null;
  }

  SessionService? get _session {
    if (widget.session != null) return widget.session;
    return getIt.isRegistered<SessionService>()
        ? getIt<SessionService>()
        : null;
  }

  Future<void> _pickPhoto(PhotoSource source) async {
    if (_pickingPhoto || _submitting) return;
    final PhotoService? photos = _photoService;
    if (photos == null) {
      setState(() => _errorMessage = 'Photo service is unavailable.');
      return;
    }

    setState(() {
      _pickingPhoto = true;
      _errorMessage = null;
    });

    try {
      final APIResult<String?> result = await photos.pick(source);
      if (!mounted) return;
      switch (result) {
        case Success(:final model):
          setState(() {
            _pickingPhoto = false;
            if (model != null) _photoPath = model;
          });
        case Failure(:final errorMessage):
          setState(() {
            _pickingPhoto = false;
            _errorMessage = errorMessage;
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pickingPhoto = false;
        _errorMessage = "Couldn't attach the photo.";
      });
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _errorMessage = null);

    if (!(_formKey.currentState?.validate() ?? false)) return;

    final PartInfo? part = widget.part ?? _selectedPart;
    if (part == null) {
      setState(() => _errorMessage = 'Please select a part.');
      return;
    }

    final FindingsRepository? repo = _repository;
    if (repo == null) {
      setState(() => _errorMessage = 'Findings repository is unavailable.');
      return;
    }

    setState(() => _submitting = true);

    final String inspectorName =
        _session?.currentUser?.name ?? 'Unknown inspector';

    final APIResult<FindingRecord> result = await repo.create(
      part: part,
      description: _descriptionController.text,
      severity: _severity,
      photoPath: _photoPath,
      inspectorName: inspectorName,
    );

    if (!mounted) return;
    switch (result) {
      case Success(:final model):
        Navigator.of(context).pop(model);
      case Failure(:final errorMessage):
        setState(() {
          _submitting = false;
          _errorMessage = errorMessage;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final List<PartInfo> parts = widget.availableParts ?? const [];

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.outlined_flag_rounded, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Add Finding',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed:
                          _submitting ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.part != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: scheme.outline.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.part!.name,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${widget.part!.assembly} • ${widget.part!.rawName}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          DropdownButtonFormField<PartInfo>(
                            key: const Key('finding_part_dropdown'),
                            initialValue: _selectedPart,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Part',
                              hintText: 'Select a part',
                            ),
                            items: parts
                                .map(
                                  (PartInfo p) => DropdownMenuItem<PartInfo>(
                                    value: p,
                                    child: Text(
                                      '${p.name} (${p.assembly})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: _submitting
                                ? null
                                : (PartInfo? value) =>
                                    setState(() => _selectedPart = value),
                            validator: (PartInfo? value) =>
                                value == null ? 'Please select a part.' : null,
                          ),

                        const SizedBox(height: 16),
                        Text(
                          'Severity',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final FindingSeverity s
                                in FindingSeverity.values)
                              ChoiceChip(
                                key: Key('severity_${s.apiValue}'),
                                selected: _severity == s,
                                onSelected: _submitting
                                    ? null
                                    : (_) => setState(() => _severity = s),
                                avatar: Icon(
                                  s.icon,
                                  size: 16,
                                  color: _severity == s
                                      ? (isDark ? Colors.white : s.color)
                                      : s.color,
                                ),
                                label: Text(s.label),
                                selectedColor: s.color.withValues(alpha: 0.2),
                                side: BorderSide(
                                  color: _severity == s
                                      ? s.color
                                      : scheme.outline,
                                ),
                              ),
                          ],
                        ),

                        const SizedBox(height: 16),
                        EvidencePhotoCard(
                          photoPath: _photoPath,
                          busy: _pickingPhoto,
                          onPick: _pickPhoto,
                          onRemove: () {
                            if (!_submitting) setState(() => _photoPath = null);
                          },
                        ),

                        const SizedBox(height: 16),
                        Text(
                          'Description',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          key: const Key('finding_description_field'),
                          controller: _descriptionController,
                          enabled: !_submitting,
                          minLines: 3,
                          maxLines: 5,
                          maxLength: 500,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText:
                                'Describe the defect, severity, or required action…',
                          ),
                          validator: (String? value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Please describe the finding.';
                            }
                            return null;
                          },
                        ),

                        if (_errorMessage != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.errorBgDark
                                  : AppColors.errorBgLight,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isDark
                                    ? AppColors.errorBorderDark
                                    : AppColors.errorBorderLight,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  size: 18,
                                  color: AppColors.fail,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          key: const Key('cancel_finding_button'),
                          onPressed: _submitting
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          key: const Key('submit_finding_button'),
                          onPressed: _submitting ? null : _submit,
                          child: _submitting
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: scheme.onPrimary,
                                  ),
                                )
                              : const Text('Save Finding'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
