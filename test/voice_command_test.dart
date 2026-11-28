// Requirement 11: voice control. Parser, spoken-name matching and the text
// read aloud for "list findings" (no microphone or TTS engine needed).
import 'dart:convert';
import 'dart:io';

import 'package:challenge/Module/Findings/model/finding_record.dart';
import 'package:challenge/Module/ShipInspector/model/part_catalog.dart';
import 'package:challenge/Module/ShipInspector/voice/findings_speech.dart';
import 'package:challenge/Module/ShipInspector/voice/voice_command.dart';
import 'package:challenge/core/services/voice_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late PartCatalog catalog;

  setUpAll(() {
    catalog = PartCatalog.fromJson(
      jsonDecode(File('assets/data/parts.json').readAsStringSync())
          as Map<String, dynamic>,
    );
  });

  VoiceCommand parse(String s) => VoiceCommandParser.parse(s);

  group('VoiceCommandParser: the commands from the spec', () {
    test('"show main engine" selects a part', () {
      final VoiceCommand c = parse('Show main engine');
      expect(c, isA<VoiceSelectPart>());
      expect((c as VoiceSelectPart).query, 'main engine');
    });

    test('"list findings" lists, never adds', () {
      expect(parse('list findings'), isA<VoiceListFindings>());
      expect(parse('show findings'), isA<VoiceListFindings>());
      expect(parse('read the findings'), isA<VoiceListFindings>());
    });

    test('"add finding" followed by dictation keeps the dictation', () {
      final VoiceCommand c =
          parse('Add finding oil leak at the fuel pump flange');
      expect(c, isA<VoiceAddFinding>());
      expect((c as VoiceAddFinding).dictation,
          'Oil leak at the fuel pump flange');
      expect(c.severity, isNull);
    });

    test('"add finding" alone asks for dictation (empty text)', () {
      final VoiceCommand c = parse('add finding');
      expect(c, isA<VoiceAddFinding>());
      expect((c as VoiceAddFinding).dictation, isEmpty);
    });

    test('severity can be spoken with the dictation', () {
      final VoiceAddFinding c = VoiceCommandParser.parseDictation(
          'high severity, cracked weld on the bracket');
      expect(c.severity, FindingSeverity.high);
      expect(c.dictation, 'Cracked weld on the bracket');
    });

    test('"reset view" and "back to ship"', () {
      expect(parse('reset view'), isA<VoiceResetView>());
      expect(parse('back to ship'), isA<VoiceExitEngineRoom>());
      expect(parse('go back to the ship'), isA<VoiceExitEngineRoom>());
      expect(parse('exit engine room'), isA<VoiceExitEngineRoom>());
    });

    test('engine room', () {
      expect(parse('engine room'), isA<VoiceEnterEngineRoom>());
      expect(parse('open the engine room'), isA<VoiceEnterEngineRoom>());
    });

    test('empty transcript is unknown', () {
      expect(parse('   '), isA<VoiceUnknown>());
    });
  });

  group('VoicePartMatcher', () {
    String? nameFor(String spoken) =>
        VoicePartMatcher.match(catalog, spoken)?.rawName;

    test('engine-room machines by their spoken names', () {
      expect(nameFor('main engine'), 'EngineRoom_MainEngine');
      expect(nameFor('aux engine 2'), 'EngineRoom_AuxEngine2');
      expect(nameFor('auxiliary engine three'), 'EngineRoom_AuxEngine3');
      expect(nameFor('air compressor one'), 'EngineRoom_AirCompressor1');
      expect(nameFor('air comp 2'), 'EngineRoom_AirCompressor2');
      expect(nameFor('cooling pump'), 'EngineRoom_CoolingPump');
      expect(nameFor('boiler'), 'EngineRoom_Boiler');
      expect(nameFor('main switchboard'), 'EngineRoom_MainSwitchboard');
    });

    test('nonsense matches nothing', () {
      expect(VoicePartMatcher.match(catalog, 'banana spaceship'), isNull);
    });
  });

  group('FindingsSpeech', () {
    FindingRecord finding(String text, FindingSeverity sev, FindingStatus st,
            DateTime at) =>
        FindingRecord(
          id: text,
          partId: 'EngineRoom_MainEngine',
          partName: 'Main Engine',
          description: text,
          severity: sev,
          status: st,
          inspectorName: 'Hendrik',
          createdAt: at,
        );

    test('reads count, severity, status, inspector and date', () {
      final String s = FindingsSpeech.describe('Main Engine', [
        finding('Oil leak', FindingSeverity.high, FindingStatus.open,
            DateTime(2026, 11, 27)),
        finding('Loose bolt', FindingSeverity.low, FindingStatus.resolved,
            DateTime(2026, 11, 20)),
      ]);
      expect(s, startsWith('Main Engine has 2 findings, 1 open.'));
      expect(s, contains('1. High severity, open: Oil leak.'));
      expect(s, contains('Reported by Hendrik on November 27.'));
      expect(s, contains('2. Low severity, closed: Loose bolt.'));
    });

    test('no part selected: reads the newest open findings', () {
      final String s = FindingsSpeech.describeOpen([
        for (int i = 0; i < 4; i++)
          finding('Leak $i', FindingSeverity.medium, FindingStatus.open,
              DateTime(2026, 11, 20 + i)),
      ]);
      expect(s, startsWith('There are 4 open findings. The newest 3:'));
      expect(s, contains('1. Main Engine, medium severity: Leak 0.'));
      expect(s, isNot(contains('Leak 3')));
      expect(s, endsWith('Select a part to hear all of its findings.'));
      expect(FindingsSpeech.describeOpen(const []), 'There are no open findings.');
    });

    test('no findings', () {
      expect(FindingsSpeech.describe('Boiler', const []),
          'Boiler has no findings.');
    });
  });

  group('VoiceErrors', () {
    test('denied permission gets a clear message', () {
      expect(VoiceErrors.describe('error_permission'),
          VoiceErrors.permissionDenied);
      expect(VoiceErrors.describe('error_insufficient_permissions'),
          VoiceErrors.permissionDenied);
    });
  });
}
