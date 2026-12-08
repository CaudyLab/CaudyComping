import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Prend ou importe des photos et les stocke dans l'appareil.
class PhotoService {
  final ImagePicker _picker = ImagePicker();
  final Uuid _uuid = const Uuid();

  Future<Directory> _photosDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(documents.path, 'photos'));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<List<String>> pickPhotos({required bool fromCamera}) async {
    try {
      if (fromCamera) {
        final XFile? image = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
          maxWidth: 1920,
          maxHeight: 1920,
        );
        if (image == null) return const <String>[];
        return <String>[await _store(await image.readAsBytes())];
      }

      final List<XFile> images = await _picker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      final saved = <String>[];
      for (final image in images) {
        saved.add(await _store(await image.readAsBytes()));
      }
      return saved;
    } catch (_) {
      return const <String>[];
    }
  }

  /// Choisit une image et la compresse un peu pour la lecture OCR/IA.
  ///
  /// Utilisé par l'import de recette depuis une capture d'écran.
  Future<String?> pickScanPhoto() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 72,
        maxWidth: 1400,
        maxHeight: 1400,
      );
      if (image == null) return null;
      return await _store(await image.readAsBytes());
    } catch (_) {
      return null;
    }
  }

  Future<String> _store(List<int> bytes) async {
    final directory = await _photosDirectory();
    final fileName = '${_uuid.v4()}.jpg';
    await File(p.join(directory.path, fileName)).writeAsBytes(bytes, flush: true);
    return fileName;
  }

  Future<File> fileFor(String fileName) async {
    final directory = await _photosDirectory();
    return File(p.join(directory.path, fileName));
  }

  Future<void> delete(String fileName) async {
    try {
      final file = await fileFor(fileName);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Le fichier n'existe peut-être déjà plus : on ignore.
    }
  }

  Future<void> deleteAll(Iterable<String> fileNames) async {
    for (final name in fileNames) {
      await delete(name);
    }
  }
}
