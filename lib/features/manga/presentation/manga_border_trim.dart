import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:anime_tv/features/manga/data/manga_image_safety.dart';
import 'package:flutter/material.dart';

/// Conservative edge-only detector with a safety margin around sampled content.
/// It is approximate: disabling trimming always restores the original page.
/// At most 15% on each edge; ambiguous, colorful, and blank pages stay intact.
Rect detectMangaBorders(Uint8List rgba, int width, int height) {
  const whole = Rect.fromLTWH(0, 0, 1, 1);
  if (width < 16 ||
      height < 16 ||
      width > 256 ||
      height > 256 ||
      rgba.length != width * height * 4) {
    return whole;
  }
  int at(int x, int y, int c) => rgba[(y * width + x) * 4 + c];
  final bg = [at(0, 0, 0), at(0, 0, 1), at(0, 0, 2)];
  // Only near-white or near-black borders; do not infer arbitrary art colors.
  if (!(bg.every((c) => c >= 235) || bg.every((c) => c <= 20))) return whole;
  bool empty(int x, int y) =>
      at(x, y, 3) >= 245 &&
      List.generate(
        3,
        (c) => (at(x, y, c) - bg[c]).abs(),
      ).every((d) => d <= 12);
  if (!empty(width - 1, 0) ||
      !empty(0, height - 1) ||
      !empty(width - 1, height - 1)) {
    return whole;
  }
  bool column(int x) {
    for (var y = 0; y < height; y++) {
      if (!empty(x, y)) return false;
    }
    return true;
  }

  bool row(int y) {
    for (var x = 0; x < width; x++) {
      if (!empty(x, y)) return false;
    }
    return true;
  }

  var left = 0, right = width - 1, top = 0, bottom = height - 1;
  while (left < width * .15 && column(left)) {
    left++;
  }
  while (right > width * .85 && column(right)) {
    right--;
  }
  while (top < height * .15 && row(top)) {
    top++;
  }
  while (bottom > height * .85 && row(bottom)) {
    bottom--;
  }
  // A solid blank image or a border wider than the cap is not a reliable crop.
  if (column(left) || column(right) || row(top) || row(bottom)) return whole;
  // Keep two sample pixels of safety around artwork/text.
  left = math.max(0, left - 2);
  right = math.min(width - 1, right + 2);
  top = math.max(0, top - 2);
  bottom = math.min(height - 1, bottom + 2);
  return Rect.fromLTRB(
    left / width,
    top / height,
    (right + 1) / width,
    (bottom + 1) / height,
  );
}

class MangaBorderTrim extends StatefulWidget {
  const MangaBorderTrim({
    required this.child,
    required this.enabled,
    required this.info,
    required this.fit,
    this.onImageInfo,
    super.key,
  });
  final Widget child;
  final bool enabled;
  final MangaImageInfo info;
  final BoxFit fit;
  final ValueChanged<MangaImageInfo>? onImageInfo;
  @override
  State<MangaBorderTrim> createState() => _MangaBorderTrimState();
}

class _MangaBorderTrimState extends State<MangaBorderTrim> {
  Rect _crop = const Rect.fromLTWH(0, 0, 1, 1);
  ui.Image? _identity;
  int _generation = 0;
  RawImage? get _raw {
    final child = widget.child;
    return child is RawImage
        ? child
        : child is Semantics && child.child is RawImage
        ? child.child as RawImage
        : null;
  }

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(MangaBorderTrim oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  void _report() {
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _generation) return;
      widget.onImageInfo?.call(
        MangaImageInfo(
          type: widget.info.type,
          width: math.max(1, (widget.info.width * _crop.width).round()),
          height: math.max(1, (widget.info.height * _crop.height).round()),
        ),
      );
    });
  }

  void _update() {
    final image = _raw?.image;
    final enabled =
        widget.enabled && widget.info.type != MangaArchiveImageType.gif;
    if (!enabled) {
      _generation++;
      _identity = null;
      _crop = const Rect.fromLTWH(0, 0, 1, 1);
      _report();
      return;
    }
    if (image == null || identical(image, _identity)) {
      _report();
      return;
    }
    _identity = image;
    final generation = ++_generation;
    final retained = image.clone();
    unawaited(() async {
      ui.Image? sample;
      ui.Picture? picture;
      try {
        // Downsample the already bounded decoder output, never decode again.
        final w = math.min(256, retained.width),
            h = math.min(256, retained.height);
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawImageRect(
          retained,
          Rect.fromLTWH(
            0,
            0,
            retained.width.toDouble(),
            retained.height.toDouble(),
          ),
          Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
          Paint()..filterQuality = FilterQuality.low,
        );
        picture = recorder.endRecording();
        sample = await picture.toImage(w, h);
        final data = await sample.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (!mounted || generation != _generation || data == null) return;
        final crop = detectMangaBorders(data.buffer.asUint8List(), w, h);
        setState(() => _crop = crop);
        _report();
      } catch (_) {
        // Cropping is optional; an analysis failure never makes a page fail.
      } finally {
        sample?.dispose();
        picture?.dispose();
        retained.dispose();
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final image = _raw?.image;
    if (!widget.enabled ||
        image == null ||
        _crop == const Rect.fromLTWH(0, 0, 1, 1)) {
      return widget.child;
    }
    final painter = SizedBox.expand(
      child: CustomPaint(
        painter: _CroppedPagePainter(image, _crop, widget.fit),
      ),
    );
    final child = widget.child;
    return child is Semantics
        ? Semantics(image: true, label: child.properties.label, child: painter)
        : painter;
  }
}

class _CroppedPagePainter extends CustomPainter {
  _CroppedPagePainter(this.image, this.crop, this.fit);
  final ui.Image image;
  final Rect crop;
  final BoxFit fit;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final source = Rect.fromLTRB(
      crop.left * image.width,
      crop.top * image.height,
      crop.right * image.width,
      crop.bottom * image.height,
    );
    final fitted = applyBoxFit(fit, source.size, size);
    final src = Alignment.center.inscribe(fitted.source, source);
    final dst = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CroppedPagePainter oldDelegate) =>
      image != oldDelegate.image ||
      crop != oldDelegate.crop ||
      fit != oldDelegate.fit;
}
