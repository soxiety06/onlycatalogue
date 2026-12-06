import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

class PhotoCropDialog extends StatefulWidget {
  final Uint8List imageBytes;
  final double? initialAspectRatio;
  final String title;

  const PhotoCropDialog({
    super.key,
    required this.imageBytes,
    this.initialAspectRatio = 3 / 4,
    this.title = 'Crop Photo',
  });

  static Future<Uint8List?> show(
    BuildContext context, {
    required Uint8List imageBytes,
    double? initialAspectRatio = 3 / 4,
    String title = 'Crop Photo',
  }) {
    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PhotoCropDialog(
        imageBytes: imageBytes,
        initialAspectRatio: initialAspectRatio,
        title: title,
      ),
    );
  }

  @override
  State<PhotoCropDialog> createState() => _PhotoCropDialogState();
}

class _PhotoCropDialogState extends State<PhotoCropDialog> {
  final CropController _cropController = CropController();
  double? _aspectRatio;
  bool _isCropping = false;

  final List<Map<String, dynamic>> _presets = const [
    {'label': '3:4 Card', 'ratio': 3 / 4},
    {'label': '4:3 Gallery', 'ratio': 4 / 3},
    {'label': '9:16 Vertical', 'ratio': 9 / 16},
    {'label': '1:1 Square', 'ratio': 1.0},
    {'label': 'Free', 'ratio': null},
  ];

  @override
  void initState() {
    super.initState();
    _aspectRatio = widget.initialAspectRatio;
  }

  void _setAspectRatio(double? ratio) {
    setState(() => _aspectRatio = ratio);
    _cropController.aspectRatio = ratio;
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    return Dialog(
      backgroundColor: AppTheme.surfaceDark,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: SizedBox(
        width: (screenSize.width * 0.92).clamp(320.0, 960.0),
        height: (screenSize.height * 0.88).clamp(440.0, 760.0),
        child: Column(
          children: [
            // Top Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.crop_rounded,
                    color: AppTheme.accentRose,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _isCropping
                        ? null
                        : () => Navigator.of(context).pop(null),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),

            // Aspect Ratio Presets Bar
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(
                children: _presets.map((preset) {
                  final ratio = preset['ratio'] as double?;
                  final isSelected = _aspectRatio == ratio;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(preset['label'] as String),
                      selected: isSelected,
                      showCheckmark: false,
                      onSelected: _isCropping
                          ? null
                          : (_) => _setAspectRatio(ratio),
                      selectedColor: AppTheme.accentRose,
                      backgroundColor: Colors.white.withValues(alpha: 0.07),
                      labelStyle: TextStyle(
                        color: isSelected ? Colors.white : Colors.white70,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isSelected
                              ? AppTheme.accentRose
                              : Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: 8),

            // Maximized Crop Viewport
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Crop(
                  image: widget.imageBytes,
                  controller: _cropController,
                  aspectRatio: _aspectRatio,
                  baseColor: Colors.black,
                  maskColor: Colors.black.withValues(alpha: 0.65),
                  radius: 12,
                  interactive: true,
                  fixCropRect: false,
                  cornerDotBuilder: (size, edgeAlignment) => Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: AppTheme.accentRose,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                  onCropped: (result) {
                    if (!mounted) return;
                    setState(() => _isCropping = false);
                    switch (result) {
                      case CropSuccess(:final croppedImage):
                        Navigator.of(context).pop(croppedImage);
                      case CropFailure(:final cause):
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Crop failed: $cause')),
                        );
                    }
                  },
                ),
              ),
            ),

            // Bottom Zoom Slider & Action Buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.pinch_rounded,
                        color: Colors.white60,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Pinch to zoom',
                        style: TextStyle(color: Colors.white60),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: _isCropping
                            ? null
                            : () => Navigator.of(context).pop(null),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(color: Colors.white60),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: _isCropping
                            ? null
                            : () {
                                setState(() => _isCropping = true);
                                _cropController.crop();
                              },
                        icon: _isCropping
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_rounded, size: 18),
                        label: Text(
                          _isCropping ? 'Applying...' : 'Apply Crop',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentRose,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
