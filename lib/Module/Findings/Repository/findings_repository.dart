import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/network/results.dart';
import '../../../core/utils/id_generator.dart';
import '../../ShipInspector/model/part_catalog.dart';
import '../model/finding_record.dart';
import 'findings_local_data_source.dart';

/// Repository for marine inspection findings stored locally in SQLite.
class FindingsRepository {
  FindingsRepository(
    this._local, {
    AssetBundle? bundle,
    DateTime Function()? clock,
  })  : _bundle = bundle ?? rootBundle,
        _clock = clock ?? DateTime.now;

  static const String sampleFindingsAsset = 'assets/data/sample_findings.json';

  final FindingsLocalDataSource _local;
  final AssetBundle _bundle;
  final DateTime Function() _clock;

  Future<APIResult<void>>? _inFlightSeed;

  /// Goes up by one after every change a user makes (finding added,
  /// resolved or reopened). Screens that show finding counts (3D Inspector
  /// badges, Home stats, the findings list) listen to it and refresh, so
  /// a change made on one screen is never left stale on another.
  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// True once the sample findings are in the database (this app run).
  bool _seeded = false;

  /// Every read makes sure the sample findings are loaded first. Before,
  /// only the 3D Inspector seeded them, so on a fresh install Home showed
  /// "0 open findings" until the ship had been opened, then suddenly 4.
  /// A failed seed never blocks the read; it is retried next time.
  Future<void> _ensureSeeded() async {
    if (_seeded) return;
    await seedIfNeeded();
  }

  /// Seeds sample findings idempotently from [sampleFindingsAsset].
  /// Concurrent calls coalesce on the same in-flight future; errors clear
  /// the cached future so subsequent retries can succeed.
  Future<APIResult<void>> seedIfNeeded() async {
    final Future<APIResult<void>>? existing = _inFlightSeed;
    if (existing != null) return existing;

    final Future<APIResult<void>> future = _doSeed();
    _inFlightSeed = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightSeed, future)) {
        _inFlightSeed = null;
      }
    }
  }

  Future<APIResult<void>> _doSeed() async {
    try {
      final String raw = await _bundle.loadString(sampleFindingsAsset);
      final Object? decoded = jsonDecode(raw);
      final List<dynamic> list = switch (decoded) {
        Map<String, dynamic> m => (m['findings'] as List?) ?? const [],
        List l => l,
        _ => const [],
      };
      final List<FindingRecord> seeds = list
          .whereType<Map<String, dynamic>>()
          .map(FindingRecord.fromJson)
          .toList();
      await _local.seedIfNeeded(seeds);
      _seeded = true;
      return const Success<void>(null);
    } catch (_) {
      return const Failure<void>(
        errorMessage: "Couldn't load sample findings.",
        errorCode: 'db-seed',
      );
    }
  }

  Future<APIResult<List<FindingRecord>>> all({FindingStatus? status}) async {
    await _ensureSeeded();
    try {
      return Success<List<FindingRecord>>(await _local.all(status: status));
    } catch (_) {
      return const Failure<List<FindingRecord>>(
        errorMessage: "Couldn't load findings.",
        errorCode: 'db-read',
      );
    }
  }

  Future<APIResult<List<FindingRecord>>> forPart(String partId) async {
    await _ensureSeeded();
    try {
      return Success<List<FindingRecord>>(await _local.forPart(partId));
    } catch (_) {
      return const Failure<List<FindingRecord>>(
        errorMessage: "Couldn't load this part's findings.",
        errorCode: 'db-read',
      );
    }
  }

  Future<APIResult<Map<String, int>>> openCountsByPart() async {
    await _ensureSeeded();
    try {
      return Success<Map<String, int>>(await _local.openCountsByPart());
    } catch (_) {
      return const Failure<Map<String, int>>(
        errorMessage: "Couldn't count open findings.",
        errorCode: 'db-read',
      );
    }
  }

  Future<APIResult<FindingRecord>> create({
    required PartInfo part,
    required String description,
    required FindingSeverity severity,
    String? photoPath,
    required String inspectorName,
  }) async {
    final String trimmedDescription = description.trim();
    if (trimmedDescription.isEmpty) {
      return const Failure<FindingRecord>(
        errorMessage: 'Please enter a finding description.',
        errorCode: 'validation',
      );
    }

    final String? normalizedPhoto =
        photoPath == null || photoPath.trim().isEmpty ? null : photoPath.trim();
    final String normalizedInspector = inspectorName.trim().isEmpty
        ? 'Unknown inspector'
        : inspectorName.trim();

    final FindingRecord record = FindingRecord(
      id: IdGenerator.newId('FND'),
      partId: part.id,
      partName: part.name,
      description: trimmedDescription,
      severity: severity,
      status: FindingStatus.open,
      photoPath: normalizedPhoto,
      inspectorName: normalizedInspector,
      createdAt: _clock(),
    );

    try {
      await _local.insert(record);
      changes.value++;
      return Success<FindingRecord>(record);
    } catch (_) {
      return const Failure<FindingRecord>(
        errorMessage: "Couldn't save the finding. Please try again.",
        errorCode: 'db-insert',
      );
    }
  }

  Future<APIResult<FindingRecord>> toggleStatus(String findingId) async {
    try {
      final List<FindingRecord> currentAll = await _local.all();
      FindingRecord? target;
      for (final FindingRecord item in currentAll) {
        if (item.id == findingId) {
          target = item;
          break;
        }
      }
      if (target == null) {
        return const Failure<FindingRecord>(
          errorMessage: 'Finding not found.',
          errorCode: 'not-found',
        );
      }
      final FindingStatus nextStatus = target.status == FindingStatus.open
          ? FindingStatus.resolved
          : FindingStatus.open;
      final FindingRecord updated =
          await _local.updateStatus(findingId, nextStatus);
      changes.value++;
      return Success<FindingRecord>(updated);
    } catch (_) {
      return const Failure<FindingRecord>(
        errorMessage: "Couldn't update the finding status.",
        errorCode: 'db-update',
      );
    }
  }
}
