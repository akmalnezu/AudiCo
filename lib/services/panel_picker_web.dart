import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'panel_picker.dart';

@JS('document.createElement')
external JSObject _createElement(String tag);

@JS('FileReader')
extension type _FileReader._(JSObject _) implements JSObject {
  external factory _FileReader();
  external void readAsArrayBuffer(JSObject blob);
  external JSAny? get result;
  external set onloadend(JSFunction? cb);
}

Future<PickedPanelImage?> pickComicPanelImage() async {
  final completer = Completer<PickedPanelImage?>();
  final input = _createElement('input');
  input['type'] = 'file'.toJS;
  input['accept'] = 'image/*'.toJS;

  input['onchange'] = ((JSAny? _) {
    final files = input['files'] as JSObject?;
    final file = files?.callMethod<JSObject?>('item'.toJS, 0.toJS);
    if (file == null) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final name = (file['name'] as JSString?)?.toDart ?? 'panel.jpg';
    final type = (file['type'] as JSString?)?.toDart ?? 'image/jpeg';
    final reader = _FileReader();
    reader.onloadend = ((JSAny? _) {
      final res = reader.result;
      if (res != null) {
        final bytes = (res as JSArrayBuffer).toDart.asUint8List();
        if (!completer.isCompleted) {
          completer.complete(
            PickedPanelImage(
              bytes: bytes,
              filename: name,
              mimeType: type.isNotEmpty ? type : 'image/jpeg',
            ),
          );
        }
      } else if (!completer.isCompleted) {
        completer.complete(null);
      }
    }).toJS;
    reader.readAsArrayBuffer(file);
  }).toJS;

  input.callMethod<JSAny?>('click'.toJS);
  return completer.future;
}
