import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/prescription_upload_service.dart';
import '../../core/theme/app_theme.dart';

/// Lets a customer attach photos of a prescription or a specific medicine
/// box before sending the order to the pharmacy.
///
/// The widget owns only the *local* selection. Uploading is the caller's job
/// (see [PrescriptionUploadService]) because the order id does not exist until
/// the order is placed — so the photos are held here and uploaded as part of
/// checkout.
class PrescriptionPicker extends StatefulWidget {
  const PrescriptionPicker({
    super.key,
    required this.files,
    required this.onChanged,
    this.note,
    this.onNoteChanged,
    this.service,
  });

  /// The currently selected images, owned by the parent.
  final List<XFile> files;

  /// Called whenever the selection changes.
  final ValueChanged<List<XFile>> onChanged;

  /// Optional free-text instructions (dosage, brand preference, …).
  final String? note;

  final ValueChanged<String>? onNoteChanged;

  /// Injectable for tests.
  final PrescriptionUploadService? service;

  @override
  State<PrescriptionPicker> createState() => _PrescriptionPickerState();
}

class _PrescriptionPickerState extends State<PrescriptionPicker> {
  late final PrescriptionUploadService _service =
      widget.service ?? PrescriptionUploadService();
  late final TextEditingController _note =
      TextEditingController(text: widget.note ?? '');
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _atLimit => widget.files.length >= PrescriptionUploadService.maxPhotos;

  Future<void> _add(ImageSource source) async {
    if (_atLimit || _busy) return;
    setState(() => _busy = true);
    try {
      final file = source == ImageSource.camera
          ? await _service.captureFromCamera()
          : await _service.pickFromGallery();
      if (file == null) return;
      if (!mounted) return;
      widget.onChanged([...widget.files, file]);
    } on PrescriptionUploadException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _remove(int index) {
    final next = [...widget.files]..removeAt(index);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.receipt_long, color: AppColors.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Attach a prescription',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '${widget.files.length}/${PrescriptionUploadService.maxPhotos}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Photograph the prescription or the medicine box so the pharmacy '
            'can prepare your order accurately.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (widget.files.isNotEmpty) ...[
            SizedBox(
              height: 88,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.files.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => _Thumbnail(
                  file: widget.files[i],
                  onRemove: () => _remove(i),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _atLimit || _busy ? null : () => _add(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('Camera'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _atLimit || _busy ? null : () => _add(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Gallery'),
                ),
              ),
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (widget.onNoteChanged != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              onChanged: widget.onNoteChanged,
              maxLines: 2,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Notes for the pharmacy (optional)',
                hintText: 'e.g. "the 500mg tablets, not the syrup"',
                border: OutlineInputBorder(),
                isDense: true,
                counterText: '',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.file, required this.onRemove});

  final XFile file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 88,
            height: 88,
            child: kIsWeb
                ? Image.network(file.path, fit: BoxFit.cover)
                : Image.file(File(file.path), fit: BoxFit.cover),
          ),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
