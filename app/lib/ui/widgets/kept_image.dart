import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/storage/picture_store.dart';

/// One for the application: the pictures belong to no page and no profile.
final pictures = PictureStore();

/// A picture of the network that the device keeps.
@immutable
class KeptImage extends ImageProvider<KeptImage> {
  const KeptImage(this.url);

  /// Decoded [width] pixels wide: no need for more than its place.
  static ImageProvider wide(Uri url, int width) =>
      ResizeImage(KeptImage('$url'), width: width);

  final String url;

  @override
  Future<KeptImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(KeptImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(
        codec: decoded(url, decode).onError<Object>((error, trace) {
          // Asked again the next time.
          scheduleMicrotask(
            () => PaintingBinding.instance.imageCache.evict(key),
          );
          return Future.error(error, trace);
        }),
        scale: 1,
      );

  static Future<ui.Codec> decoded(
    String url,
    ImageDecoderCallback decode, {
    ui.TargetImageSizeCallback? size,
  }) async {
    final bytes = await pictures.bytes(url);
    try {
      return await decode(
        await ui.ImmutableBuffer.fromUint8List(bytes),
        getTargetSize: size,
      );
    } on Object {
      unawaited(pictures.forget(url));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is KeptImage && other.url == url;

  @override
  int get hashCode => Object.hash(KeptImage, url);
}
