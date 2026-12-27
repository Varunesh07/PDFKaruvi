import '../models/pdf_models.dart';

/// Pure geometry helpers for Image-to-PDF page sizing and fit/fill placement.
class ImageLayoutMath {
  const ImageLayoutMath._();

  /// Computes PDF page dimensions `(widthPt, heightPt)` for an image.
  static ({double widthPt, double heightPt}) resolvePageSize({
    required int imageWidthPx,
    required int imageHeightPx,
    required TargetPageSize pageSize,
    required PageOrientationMode orientation,
    double assumedDpi = 150.0,
  }) {
    double w;
    double h;
    if (pageSize == TargetPageSize.original) {
      final safeDpi = assumedDpi <= 0 ? 150.0 : assumedDpi;
      w = imageWidthPx * 72.0 / safeDpi;
      h = imageHeightPx * 72.0 / safeDpi;
    } else {
      w = pageSize.widthPt;
      h = pageSize.heightPt;
    }

    final isImageLandscape = imageWidthPx > imageHeightPx;
    final wantsLandscape = switch (orientation) {
      PageOrientationMode.auto => isImageLandscape,
      PageOrientationMode.portrait => false,
      PageOrientationMode.landscape => true,
    };

    if (wantsLandscape && h > w) {
      return (widthPt: h, heightPt: w);
    }
    if (!wantsLandscape && w > h) {
      return (widthPt: h, heightPt: w);
    }
    return (widthPt: w, heightPt: h);
  }

  /// Computes aspect-preserving image placement rect inside `(boxW, boxH)`.
  /// For [ImageFitMode.fit], rect fits entirely inside the box.
  /// For [ImageFitMode.fill], rect covers the entire box (caller clips overflow).
  static ({double x, double y, double width, double height}) computePlacement({
    required double imageWidth,
    required double imageHeight,
    required double boxWidth,
    required double boxHeight,
    required ImageFitMode fitMode,
  }) {
    if (imageWidth <= 0 || imageHeight <= 0 || boxWidth <= 0 || boxHeight <= 0) {
      return (x: 0, y: 0, width: boxWidth, height: boxHeight);
    }
    final scaleX = boxWidth / imageWidth;
    final scaleY = boxHeight / imageHeight;
    final scale = fitMode == ImageFitMode.fit
        ? (scaleX < scaleY ? scaleX : scaleY)
        : (scaleX > scaleY ? scaleX : scaleY);
    final w = imageWidth * scale;
    final h = imageHeight * scale;
    return (
      x: (boxWidth - w) / 2.0,
      y: (boxHeight - h) / 2.0,
      width: w,
      height: h,
    );
  }

  /// Computes clamped pixel dimensions when rendering a PDF page at [dpi].
  /// Guards against runaway memory on poster-sized PDFs (default cap 6000 px max edge).
  static ({int widthPx, int heightPx, bool clamped}) computeRenderPixels({
    required double pageWidthPt,
    required double pageHeightPt,
    required int dpi,
    int maxEdgePx = 6000,
  }) {
    final rawW = (pageWidthPt * dpi / 72.0).round().clamp(1, 100000);
    final rawH = (pageHeightPt * dpi / 72.0).round().clamp(1, 100000);
    final longest = rawW > rawH ? rawW : rawH;
    if (longest <= maxEdgePx) {
      return (widthPx: rawW, heightPx: rawH, clamped: false);
    }
    final scale = maxEdgePx / longest;
    return (
      widthPx: (rawW * scale).round().clamp(1, maxEdgePx),
      heightPx: (rawH * scale).round().clamp(1, maxEdgePx),
      clamped: true,
    );
  }
}
