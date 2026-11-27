import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../network/results.dart';
import '../utils/id_generator.dart';

enum PhotoSource { camera, gallery }

/// Takes or picks an evidence photo and keeps a copy in the app's own
/// documents folder (the picker's temp file can be deleted by the system).
///
/// Returns Success(path), Success(null) if the user cancelled,
/// or Failure with a readable message (e.g. permission denied).
class PhotoService {
  PhotoService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  Future<APIResult<String?>> pick(PhotoSource source) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source == PhotoSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        // Keep files small: fast to save and show, fine as evidence.
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 75,
      );
      if (file == null) return const Success(null); // cancelled
      return Success(await _keep(file));
    } on PlatformException catch (e) {
      final bool denied = e.code.contains('denied');
      return Failure(
        errorMessage: denied
            ? (source == PhotoSource.camera
                ? 'Camera permission denied. Allow it in Settings to take photos.'
                : 'Photo access denied. Allow it in Settings to choose photos.')
            : "Couldn't open the ${source == PhotoSource.camera ? 'camera' : 'gallery'}.",
        errorCode: e.code,
      );
    } catch (_) {
      return const Failure(errorMessage: "Couldn't save the photo.");
    }
  }

  Future<String> _keep(XFile file) async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory folder = Directory('${docs.path}/evidence_photos');
    if (!folder.existsSync()) await folder.create(recursive: true);
    final String path = '${folder.path}/${IdGenerator.newId('IMG')}.jpg';
    await file.saveTo(path);
    return path;
  }
}
