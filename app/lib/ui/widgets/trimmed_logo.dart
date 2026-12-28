import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'kept_image.dart';
import 'logo_trim.dart';

/// The logo of a channel from the network, without the empty space around it.
@immutable
class TrimmedLogo extends ImageProvider<TrimmedLogo> {
  const TrimmedLogo(this.url);

  final String url;

  /// Read no larger than this, then kept no larger than a tile needs.
  static const _read = 640;
  static const _kept = 400;

  @override
  Future<TrimmedLogo> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    TrimmedLogo key,
    ImageDecoderCallback decode,
  ) =>
      OneFrameImageStreamCompleter(_load(decode));

  Future<ImageInfo> _load(ImageDecoderCallback decode) async {
    try {
      final whole = await _fetch(decode);
      return ImageInfo(image: await _trim(whole));
    } on Object {
      // Asked again the next time, as the network images do.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  Future<ui.Image> _fetch(ImageDecoderCallback decode) async {
    final codec = await KeptImage.decoded(
      url,
      decode,
      size: (width, height) => _within(width, height, _read),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static ui.TargetImageSize _within(int width, int height, int most) {
    final scale = most / max(width, height);
    return scale >= 1
        ? ui.TargetImageSize(width: width, height: height)
        : ui.TargetImageSize(
            width: max(1, (width * scale).round()),
            height: max(1, (height * scale).round()),
          );
  }

  static Future<ui.Image> _trim(ui.Image whole) async {
    final data = await whole.toByteData();
    if (data == null) return whole;
    final rgba = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    final part = trimOf(rgba, whole.width, whole.height);
    final buffer =
        await ui.ImmutableBuffer.fromUint8List(cut(rgba, whole.width, part));
    whole.dispose();
    final size = _within(part.width, part.height, _kept);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: part.width,
      height: part.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec(
      targetWidth: size.width,
      targetHeight: size.height,
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    return frame.image;
  }

  @override
  bool operator ==(Object other) => other is TrimmedLogo && other.url == url;

  @override
  int get hashCode => Object.hash(TrimmedLogo, url);
}
