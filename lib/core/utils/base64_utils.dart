import 'dart:convert';
import 'dart:typed_data';

/// Top-level so it can be handed to `compute`: decoding a user's `image_1920`
/// on the UI isolate janks the first paint of the profile screen.
Uint8List decodeBase64ToBytes(String data) {
  return base64Decode(data);
}
