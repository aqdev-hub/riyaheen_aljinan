import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// إطار صورة يتمدّد **عموديًا فقط** (ثلاثة أشرطة: علوي ثابت، وسطي يتمدّد،
/// سفلي ثابت) ويُلائم عرض الصندوق تمامًا. بهذا لا تتشوّه الزخارف أفقيًا
/// (الزهور في الزوايا، الجوهرة في منتصف الحافة العلوية) مهما كان الارتفاع.
///
/// [topBand]/[bottomBand]/[insets] بوحدة بكسل الصورة الأصلية؛ تُحوَّل
/// تلقائيًا إلى وحدات منطقية حسب عرض الصندوق، فيبقى المحتوى داخل الإطار.
class BandFrame extends StatefulWidget {
  final String asset;
  final double topBand;
  final double bottomBand;
  final EdgeInsets insets;
  final bool expand;
  final Widget child;

  const BandFrame({
    super.key,
    required this.asset,
    required this.topBand,
    required this.bottomBand,
    required this.insets,
    required this.child,
    this.expand = false,
  });

  @override
  State<BandFrame> createState() => _BandFrameState();
}

class _BandFrameState extends State<BandFrame> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _info;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant BandFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset != widget.asset) _resolve();
  }

  void _resolve() {
    final stream = AssetImage(widget.asset).resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener!);
    _stream = stream;
    _listener = ImageStreamListener((info, _) {
      final old = _info;
      _info = info.clone();
      old?.dispose();
      if (mounted) setState(() {});
    });
    stream.addListener(_listener!);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener!);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final boxW = c.hasBoundedWidth ? c.maxWidth : MediaQuery.sizeOf(context).width;
        final image = _info?.image;
        final k = image == null ? 2.0 : image.width / boxW;
        final pad = EdgeInsets.fromLTRB(
          widget.insets.left / k,
          widget.insets.top / k,
          widget.insets.right / k,
          widget.insets.bottom / k,
        );
        final inner = Padding(padding: pad, child: widget.child);
        return CustomPaint(
          painter: _BandPainter(image, widget.topBand, widget.bottomBand),
          child: widget.expand
              ? SizedBox(width: boxW, height: c.hasBoundedHeight ? c.maxHeight : null, child: inner)
              : ConstrainedBox(
                  constraints: BoxConstraints(minHeight: (widget.topBand + widget.bottomBand) / k, minWidth: boxW),
                  child: inner,
                ),
        );
      },
    );
  }
}

class _BandPainter extends CustomPainter {
  final ui.Image? image;
  final double top;
  final double bottom;
  _BandPainter(this.image, this.top, this.bottom);

  @override
  void paint(Canvas canvas, Size size) {
    final img = image;
    if (img == null || size.isEmpty) return;
    final k = img.width / size.width;
    final iw = img.width.toDouble();
    final ih = img.height.toDouble();
    final paint = Paint()..filterQuality = FilterQuality.high;

    if (size.height < (top + bottom) / k) {
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih), Offset.zero & size, paint);
      return;
    }
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, iw, top), Rect.fromLTWH(0, 0, size.width, top / k), paint);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, top, iw, ih - top - bottom),
      Rect.fromLTWH(0, top / k, size.width, size.height - (top + bottom) / k),
      paint,
    );
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, ih - bottom, iw, bottom),
      Rect.fromLTWH(0, size.height - bottom / k, size.width, bottom / k),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _BandPainter old) =>
      old.image != image || old.top != top || old.bottom != bottom;
}
