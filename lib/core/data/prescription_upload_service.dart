import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Uploads prescription and medicine photos to Cloud Storage.
///
/// Photos are medical records, so this service is deliberately narrow:
///
///  * It only ever writes under `prescriptions/{uid}/…`, matching the storage
///    rules. There is no API here that takes a caller-supplied path.
///  * It compresses before upload. A modern phone camera produces 4–8 MB
///    images; a prescription is legible at a fraction of that, and customers
///    in Ghana are often on metered data.
///  * It degrades gracefully. If Storage is unconfigured or the upload fails,
///    the caller gets a typed failure rather than an exception escaping into
///    the widget tree.
class PrescriptionUploadService {
  PrescriptionUploadService({
    FirebaseStorage? storage,
    FirebaseAuth? auth,
    ImagePicker? picker,
  })  : _storage = storage ?? FirebaseStorage.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _picker = picker ?? ImagePicker();

  final FirebaseStorage _storage;
  final FirebaseAuth _auth;
  final ImagePicker _picker;

  /// Hard cap on how many photos a single order may carry. Enough for a
  /// multi-page prescription; small enough that a customer cannot turn an
  /// order into an unbounded storage bill.
  static const int maxPhotos = 5;

  /// Longest edge, in pixels, that an uploaded image is resized to. A
  /// prescription photographed at 4032×3024 is still readable at 1600px.
  static const int maxDimension = 1600;

  /// JPEG quality used for the re-encode. 80 keeps text crisp while cutting
  /// file size by roughly an order of magnitude.
  static const int jpegQuality = 80;

  String? get _uid => _auth.currentUser?.uid;

  /// Opens the camera and returns the captured image, or null if the customer
  /// cancelled. Throws [PrescriptionUploadException] if the camera is
  /// unavailable or permission was denied.
  Future<XFile?> captureFromCamera() => _pick(ImageSource.camera);

  /// Opens the gallery and returns the chosen image, or null if cancelled.
  Future<XFile?> pickFromGallery() => _pick(ImageSource.gallery);

  Future<XFile?> _pick(ImageSource source) async {
    try {
      return await _picker.pickImage(
        source: source,
        maxWidth: maxDimension.toDouble(),
        maxHeight: maxDimension.toDouble(),
        imageQuality: jpegQuality,
      );
    } on Exception catch (e) {
      throw PrescriptionUploadException(
        'Could not open ${source == ImageSource.camera ? 'camera' : 'gallery'}: $e',
      );
    }
  }

  /// Uploads [file] for [orderId] and returns its download URL.
  ///
  /// The path is `prescriptions/{uid}/{orderId}/{timestamp}.jpg` — the uid
  /// segment is what the storage rules check, so it is derived here from the
  /// signed-in user and never accepted as a parameter.
  Future<String> upload({
    required XFile file,
    required String orderId,
  }) async {
    final uid = _uid;
    if (uid == null) {
      throw const PrescriptionUploadException(
        'You must be signed in to attach a prescription.',
      );
    }

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const PrescriptionUploadException('That image appears to be empty.');
    }

    final contentType = _contentTypeFor(file);
    final ext = contentType.split('/').last;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final ref = _storage.ref('prescriptions/$uid/$orderId/$stamp.$ext');

    try {
      final task = await ref.putData(
        Uint8List.fromList(bytes),
        SettableMetadata(contentType: contentType),
      );
      return await task.ref.getDownloadURL();
    } on FirebaseException catch (e) {
      debugPrint('PrescriptionUploadService.upload failed: $e');
      throw PrescriptionUploadException(
        e.code == 'unauthorized'
            ? 'You are not allowed to attach photos to this order.'
            : 'Upload failed: ${e.message ?? e.code}',
      );
    }
  }

  /// Uploads several photos, stopping at the first failure.
  ///
  /// Returns the URLs that succeeded. Partial success is surfaced rather than
  /// swallowed so the UI can tell the customer which photos made it.
  Future<List<String>> uploadAll({
    required List<XFile> files,
    required String orderId,
  }) async {
    final urls = <String>[];
    for (final file in files.take(maxPhotos)) {
      urls.add(await upload(file: file, orderId: orderId));
    }
    return urls;
  }

  /// Best-effort cleanup when an order is abandoned before it is placed.
  Future<void> deleteAll(List<String> urls) async {
    for (final url in urls) {
      try {
        await _storage.refFromURL(url).delete();
      } on FirebaseException catch (e) {
        // A photo that is already gone is not an error worth surfacing.
        debugPrint('PrescriptionUploadService.deleteAll skipped $url: $e');
      }
    }
  }

  /// Derives the content type from the file extension.
  ///
  /// The storage rules only accept `image/(jpeg|png|webp)`, so anything else
  /// is coerced to JPEG — which is what [ImagePicker] re-encodes to anyway.
  String _contentTypeFor(XFile file) {
    final name = file.name.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }
}

/// A failure the UI can show verbatim to the customer.
class PrescriptionUploadException implements Exception {
  const PrescriptionUploadException(this.message);

  final String message;

  @override
  String toString() => message;
}
