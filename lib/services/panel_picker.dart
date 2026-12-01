import 'dart:typed_data';
import 'panel_picker_stub.dart' if (dart.library.js_interop) 'panel_picker_web.dart' as impl;

class PickedPanelImage {
  const PickedPanelImage({
    required this.bytes,
    required this.filename,
    required this.mimeType,
  });
  final Uint8List bytes;
  final String filename;
  final String mimeType;
}

/// Memilih file gambar panel komik secara nyata pada Flutter Web.
Future<PickedPanelImage?> pickComicPanelImage() => impl.pickComicPanelImage();
