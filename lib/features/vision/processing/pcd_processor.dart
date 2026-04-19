import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class PcdProcessingOptions {
  final double contrast;
  final int brightness;
  final int gaussianRadius;
  final double unsharpAmount;
  final double edgeGain;
  final bool useOtsuThreshold;
  final int threshold;
  final int medianKernelSize;
  final double gamma;

  const PcdProcessingOptions({
    this.contrast = 1.35,
    this.brightness = 12,
    this.gaussianRadius = 2,
    this.unsharpAmount = 1.4,
    this.edgeGain = 1.0,
    this.useOtsuThreshold = true,
    this.threshold = 128,
    this.medianKernelSize = 3,
    this.gamma = 0.85,
  });

  PcdProcessingOptions copyWith({
    double? contrast,
    int? brightness,
    int? gaussianRadius,
    double? unsharpAmount,
    double? edgeGain,
    bool? useOtsuThreshold,
    int? threshold,
    int? medianKernelSize,
    double? gamma,
  }) {
    return PcdProcessingOptions(
      contrast: contrast ?? this.contrast,
      brightness: brightness ?? this.brightness,
      gaussianRadius: gaussianRadius ?? this.gaussianRadius,
      unsharpAmount: unsharpAmount ?? this.unsharpAmount,
      edgeGain: edgeGain ?? this.edgeGain,
      useOtsuThreshold: useOtsuThreshold ?? this.useOtsuThreshold,
      threshold: threshold ?? this.threshold,
      medianKernelSize: medianKernelSize ?? this.medianKernelSize,
      gamma: gamma ?? this.gamma,
    );
  }
}

class PcdProcessingResult {
  final Uint8List original;
  final Uint8List grayscale;
  final Uint8List contrastBrightness;
  final Uint8List histogramEqualized;
  final Uint8List gaussianBlur;
  final Uint8List sharpen;
  final Uint8List edge;
  final Uint8List binaryThreshold;
  final Uint8List median;
  final Uint8List gamma;
  final Uint8List fourier;
  final Uint8List inverseFourier;
  final Uint8List convexHull;
  final List<int> histogram;

  const PcdProcessingResult({
    required this.original,
    required this.grayscale,
    required this.contrastBrightness,
    required this.histogramEqualized,
    required this.gaussianBlur,
    required this.sharpen,
    required this.edge,
    required this.binaryThreshold,
    required this.median,
    required this.gamma,
    required this.fourier,
    required this.inverseFourier,
    required this.convexHull,
    required this.histogram,
  });
}

Future<PcdProcessingResult> processPcdImage(
  String imagePath, {
  PcdProcessingOptions options = const PcdProcessingOptions(),
}) async {
  final Uint8List rawBytes = await File(imagePath).readAsBytes();
  final img.Image? decoded = img.decodeImage(rawBytes);
  if (decoded == null) {
    throw Exception('Failed to decode image from camera capture.');
  }

  final int targetWidth = min(decoded.width, 960);
  final img.Image original = img.copyResize(decoded, width: targetWidth);
  final img.Image gray = _toGray(original);
  final img.Image contrastBrightness = _adjustContrastBrightness(
    gray,
    contrast: options.contrast,
    brightness: options.brightness,
  );
  final img.Image histogramEqualized = _equalizeHistogram(contrastBrightness);
  final img.Image gaussianBlur = _gaussianBlur(
    histogramEqualized,
    radius: options.gaussianRadius,
  );
  final img.Image sharpen = _unsharpMask(
    histogramEqualized,
    gaussianBlur,
    amount: options.unsharpAmount,
  );
  final img.Image edge = _sobelEdgeDetection(
    sharpen,
    gain: options.edgeGain,
  );
  final img.Image binaryThreshold = _binaryThreshold(
    edge,
    useOtsu: options.useOtsuThreshold,
    manualThreshold: options.threshold,
  );
  final img.Image median = _medianFilter(
    binaryThreshold,
    kernelSize: options.medianKernelSize,
  );
  final img.Image gamma = _gammaCorrection(median, options.gamma);

  final List<int> histogram = _computeHistogram(histogramEqualized);
  final _FourierBundle fourierBundle = _computeFourier(gray);
  final img.Image fourier = _buildFourierSpectrumImage(fourierBundle);
  final img.Image inverseFourier = _inverseFourierImage(fourierBundle);
  final img.Image convexHull = _buildConvexHullOverlay(edge, original);

  return PcdProcessingResult(
    original: Uint8List.fromList(img.encodePng(original)),
    grayscale: Uint8List.fromList(img.encodePng(gray)),
    contrastBrightness: Uint8List.fromList(img.encodePng(contrastBrightness)),
    histogramEqualized: Uint8List.fromList(img.encodePng(histogramEqualized)),
    gaussianBlur: Uint8List.fromList(img.encodePng(gaussianBlur)),
    sharpen: Uint8List.fromList(img.encodePng(sharpen)),
    edge: Uint8List.fromList(img.encodePng(edge)),
    binaryThreshold: Uint8List.fromList(img.encodePng(binaryThreshold)),
    median: Uint8List.fromList(img.encodePng(median)),
    gamma: Uint8List.fromList(img.encodePng(gamma)),
    fourier: Uint8List.fromList(img.encodePng(fourier)),
    inverseFourier: Uint8List.fromList(img.encodePng(inverseFourier)),
    convexHull: Uint8List.fromList(img.encodePng(convexHull)),
    histogram: histogram,
  );
}

Uint8List applyGammaToEncodedImage(
  Uint8List encodedBytes, {
  required double gamma,
}) {
  final img.Image? decoded = img.decodeImage(encodedBytes);
  if (decoded == null) {
    throw Exception('Failed to decode image for gamma filter.');
  }

  final img.Image gray = _toGray(decoded);
  final img.Image filtered = _gammaCorrection(gray, gamma);
  return Uint8List.fromList(img.encodePng(filtered));
}

Uint8List applyMedianToEncodedImage(
  Uint8List encodedBytes, {
  required int kernelSize,
}) {
  final img.Image? decoded = img.decodeImage(encodedBytes);
  if (decoded == null) {
    throw Exception('Failed to decode image for median filter.');
  }

  final img.Image gray = _toGray(decoded);
  final img.Image filtered = _medianFilter(gray, kernelSize: kernelSize);
  return Uint8List.fromList(img.encodePng(filtered));
}

img.Image _toGray(img.Image src) {
  final img.Image out = img.Image.from(src);
  for (int y = 0; y < src.height; y++) {
    for (int x = 0; x < src.width; x++) {
      final p = src.getPixel(x, y);
      final int g =
          (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
      out.setPixelRgba(x, y, g, g, g, p.a.toInt());
    }
  }
  return out;
}

img.Image _adjustContrastBrightness(
  img.Image src, {
  required double contrast,
  required int brightness,
}) {
  final img.Image out = img.Image.from(src);
  for (int y = 0; y < src.height; y++) {
    for (int x = 0; x < src.width; x++) {
      final p = src.getPixel(x, y);
      final int r =
          _clampColor((((p.r - 128) * contrast + 128) + brightness).round());
      final int g =
          _clampColor((((p.g - 128) * contrast + 128) + brightness).round());
      final int b =
          _clampColor((((p.b - 128) * contrast + 128) + brightness).round());
      out.setPixelRgba(x, y, r, g, b, p.a.toInt());
    }
  }
  return out;
}

img.Image _equalizeHistogram(img.Image grayLike) {
  final List<int> hist = _computeHistogram(grayLike);
  final int total = grayLike.width * grayLike.height;
  if (total == 0) {
    return img.Image.from(grayLike);
  }

  final List<double> cdf = List<double>.filled(256, 0);
  int cumulative = 0;
  for (int i = 0; i < 256; i++) {
    cumulative += hist[i];
    cdf[i] = cumulative / total;
  }

  int minNonZero = 0;
  while (minNonZero < 255 && hist[minNonZero] == 0) {
    minNonZero++;
  }
  final double cdfMin = cdf[minNonZero];

  final img.Image out = img.Image.from(grayLike);
  for (int y = 0; y < grayLike.height; y++) {
    for (int x = 0; x < grayLike.width; x++) {
      final int v = grayLike.getPixel(x, y).r.toInt().clamp(0, 255);
      final double normalized =
          cdf[v] <= cdfMin ? 0 : ((cdf[v] - cdfMin) / (1 - cdfMin)).clamp(0, 1);
      final int nv = _clampColor((normalized * 255).round());
      out.setPixelRgba(x, y, nv, nv, nv, grayLike.getPixel(x, y).a.toInt());
    }
  }
  return out;
}

img.Image _gaussianBlur(img.Image src, {required int radius}) {
  final img.Image out = img.Image.from(src);
  final int safeRadius = radius.clamp(1, 8);
  img.gaussianBlur(out, radius: safeRadius);
  return out;
}

img.Image _unsharpMask(
  img.Image src,
  img.Image blurred, {
  required double amount,
}) {
  final img.Image out = img.Image.from(src);
  for (int y = 0; y < src.height; y++) {
    for (int x = 0; x < src.width; x++) {
      final int base = src.getPixel(x, y).r.toInt();
      final int blur = blurred.getPixel(x, y).r.toInt();
      final int highBoost =
          _clampColor((base + amount * (base - blur)).round());
      out.setPixelRgba(x, y, highBoost, highBoost, highBoost, 255);
    }
  }
  return out;
}

img.Image _sobelEdgeDetection(img.Image src, {required double gain}) {
  final img.Image out = img.Image.from(src);
  const List<int> gx = <int>[
    -1,
    0,
    1,
    -2,
    0,
    2,
    -1,
    0,
    1,
  ];
  const List<int> gy = <int>[
    -1,
    -2,
    -1,
    0,
    0,
    0,
    1,
    2,
    1,
  ];

  for (int y = 0; y < src.height; y++) {
    for (int x = 0; x < src.width; x++) {
      int sx = 0;
      int sy = 0;
      int idx = 0;
      for (int ky = -1; ky <= 1; ky++) {
        for (int kx = -1; kx <= 1; kx++) {
          final int px = (x + kx).clamp(0, src.width - 1);
          final int py = (y + ky).clamp(0, src.height - 1);
          final int v = src.getPixel(px, py).r.toInt();
          sx += v * gx[idx];
          sy += v * gy[idx];
          idx++;
        }
      }
      final int mag = _clampColor(
        (sqrt((sx * sx + sy * sy).toDouble()) * gain).round(),
      );
      out.setPixelRgba(x, y, mag, mag, mag, 255);
    }
  }

  return out;
}

img.Image _binaryThreshold(
  img.Image src, {
  required bool useOtsu,
  required int manualThreshold,
}) {
  final int threshold =
      useOtsu ? _otsuThreshold(src) : manualThreshold.clamp(0, 255);
  final img.Image out = img.Image.from(src);
  for (int y = 0; y < src.height; y++) {
    for (int x = 0; x < src.width; x++) {
      final int v = src.getPixel(x, y).r.toInt();
      final int b = v >= threshold ? 255 : 0;
      out.setPixelRgba(x, y, b, b, b, 255);
    }
  }
  return out;
}

img.Image _medianFilter(img.Image src, {required int kernelSize}) {
  final int safeKernel =
      kernelSize < 3 ? 3 : (kernelSize.isEven ? kernelSize + 1 : kernelSize);
  final int radius = safeKernel ~/ 2;
  final img.Image out = img.Image.from(src);
  final List<int> values = List<int>.filled(safeKernel * safeKernel, 0);

  for (int y = 0; y < src.height; y++) {
    for (int x = 0; x < src.width; x++) {
      int idx = 0;
      for (int ky = -radius; ky <= radius; ky++) {
        for (int kx = -radius; kx <= radius; kx++) {
          final int px = (x + kx).clamp(0, src.width - 1);
          final int py = (y + ky).clamp(0, src.height - 1);
          values[idx++] = src.getPixel(px, py).r.toInt();
        }
      }
      values.sort();
      final int m = values[values.length ~/ 2];
      out.setPixelRgba(x, y, m, m, m, 255);
    }
  }

  return out;
}

img.Image _gammaCorrection(img.Image src, double gamma) {
  final img.Image out = img.Image.from(src);
  final double invGamma = 1 / gamma;
  final List<int> lut = List<int>.generate(256, (int i) {
    return _clampColor((pow(i / 255.0, invGamma) * 255).round());
  });

  for (int y = 0; y < src.height; y++) {
    for (int x = 0; x < src.width; x++) {
      final int v = src.getPixel(x, y).r.toInt();
      final int nv = lut[v.clamp(0, 255)];
      out.setPixelRgba(x, y, nv, nv, nv, 255);
    }
  }
  return out;
}

List<int> _computeHistogram(img.Image gray) {
  final List<int> bins = List<int>.filled(256, 0);
  for (int y = 0; y < gray.height; y++) {
    for (int x = 0; x < gray.width; x++) {
      final p = gray.getPixel(x, y);
      bins[p.r.toInt().clamp(0, 255)]++;
    }
  }
  return bins;
}

class _FourierBundle {
  final int side;
  final List<List<double>> real;
  final List<List<double>> imag;
  final List<List<double>> magnitude;

  const _FourierBundle({
    required this.side,
    required this.real,
    required this.imag,
    required this.magnitude,
  });
}

_FourierBundle _computeFourier(img.Image gray) {
  const int maxSide = 48;
  final int side = min(min(gray.width, gray.height), maxSide);
  final int offsetX = (gray.width - side) ~/ 2;
  final int offsetY = (gray.height - side) ~/ 2;

  final List<List<double>> intensity = List<List<double>>.generate(
    side,
    (_) => List<double>.filled(side, 0),
  );

  for (int y = 0; y < side; y++) {
    for (int x = 0; x < side; x++) {
      final p = gray.getPixel(offsetX + x, offsetY + y);
      intensity[y][x] = p.r.toDouble() / 255.0;
    }
  }

  final List<List<double>> real = List<List<double>>.generate(
    side,
    (_) => List<double>.filled(side, 0),
  );
  final List<List<double>> imag = List<List<double>>.generate(
    side,
    (_) => List<double>.filled(side, 0),
  );
  final List<List<double>> magnitude = List<List<double>>.generate(
    side,
    (_) => List<double>.filled(side, 0),
  );

  double maxMag = 0;
  for (int v = 0; v < side; v++) {
    for (int u = 0; u < side; u++) {
      double re = 0;
      double im = 0;
      for (int y = 0; y < side; y++) {
        for (int x = 0; x < side; x++) {
          final double angle = -2 * pi * ((u * x + v * y) / side);
          final double val = intensity[y][x];
          re += val * cos(angle);
          im += val * sin(angle);
        }
      }

      final double mag = log(1 + sqrt(re * re + im * im));
      real[v][u] = re;
      imag[v][u] = im;
      magnitude[v][u] = mag;
      if (mag > maxMag) {
        maxMag = mag;
      }
    }
  }

  if (maxMag > 0) {
    for (int v = 0; v < side; v++) {
      for (int u = 0; u < side; u++) {
        magnitude[v][u] = magnitude[v][u] / maxMag;
      }
    }
  }

  return _FourierBundle(
    side: side,
    real: real,
    imag: imag,
    magnitude: magnitude,
  );
}

img.Image _buildFourierSpectrumImage(_FourierBundle bundle) {
  final int side = bundle.side;

  final img.Image spectrum = img.Image(width: side, height: side);
  for (int v = 0; v < side; v++) {
    for (int u = 0; u < side; u++) {
      final int shiftedU = (u + side ~/ 2) % side;
      final int shiftedV = (v + side ~/ 2) % side;
      final int c = _clampColor((bundle.magnitude[v][u] * 255).round());
      spectrum.setPixelRgba(shiftedU, shiftedV, c, c, c, 255);
    }
  }

  return img.copyResize(spectrum,
      width: 320, interpolation: img.Interpolation.nearest);
}

img.Image _inverseFourierImage(_FourierBundle bundle) {
  final int side = bundle.side;
  final img.Image out = img.Image(width: side, height: side);
  final double norm = 1 / (side * side);

  double maxV = 0;
  final List<List<double>> spatial = List<List<double>>.generate(
    side,
    (_) => List<double>.filled(side, 0),
  );

  for (int y = 0; y < side; y++) {
    for (int x = 0; x < side; x++) {
      double re = 0;
      for (int v = 0; v < side; v++) {
        for (int u = 0; u < side; u++) {
          final double angle = 2 * pi * ((u * x + v * y) / side);
          re += bundle.real[v][u] * cos(angle) - bundle.imag[v][u] * sin(angle);
        }
      }
      final double value = (re * norm).abs();
      spatial[y][x] = value;
      if (value > maxV) {
        maxV = value;
      }
    }
  }

  for (int y = 0; y < side; y++) {
    for (int x = 0; x < side; x++) {
      final int c =
          maxV == 0 ? 0 : _clampColor(((spatial[y][x] / maxV) * 255).round());
      out.setPixelRgba(x, y, c, c, c, 255);
    }
  }

  return img.copyResize(
    out,
    width: 320,
    interpolation: img.Interpolation.nearest,
  );
}

int _otsuThreshold(img.Image src) {
  final List<int> hist = _computeHistogram(src);
  final int total = src.width * src.height;
  if (total == 0) {
    return 128;
  }

  double sum = 0;
  for (int i = 0; i < 256; i++) {
    sum += i * hist[i];
  }

  double sumB = 0;
  int wB = 0;
  int threshold = 0;
  double maxVariance = 0;

  for (int i = 0; i < 256; i++) {
    wB += hist[i];
    if (wB == 0) {
      continue;
    }
    final int wF = total - wB;
    if (wF == 0) {
      break;
    }

    sumB += i * hist[i];
    final double mB = sumB / wB;
    final double mF = (sum - sumB) / wF;
    final double variance = wB * wF * (mB - mF) * (mB - mF);

    if (variance > maxVariance) {
      maxVariance = variance;
      threshold = i;
    }
  }

  return threshold;
}

img.Image _buildConvexHullOverlay(img.Image edgeMap, img.Image original) {
  final List<Point<int>> points = <Point<int>>[];

  for (int y = 0; y < edgeMap.height; y += 2) {
    for (int x = 0; x < edgeMap.width; x += 2) {
      final p = edgeMap.getPixel(x, y);
      if (p.r > 170) {
        points.add(Point<int>(x, y));
      }
    }
  }

  final img.Image overlay = img.Image.from(original);
  if (points.length < 3) {
    return overlay;
  }

  final List<Point<int>> hull = _convexHull(points);
  if (hull.length < 3) {
    return overlay;
  }

  for (int i = 0; i < hull.length; i++) {
    final Point<int> a = hull[i];
    final Point<int> b = hull[(i + 1) % hull.length];
    _drawLine(overlay, a.x, a.y, b.x, b.y, 0, 255, 120);
  }

  return overlay;
}

List<Point<int>> _convexHull(List<Point<int>> pts) {
  final List<Point<int>> points = List<Point<int>>.from(pts)
    ..sort((a, b) => a.x == b.x ? a.y.compareTo(b.y) : a.x.compareTo(b.x));

  if (points.length <= 1) {
    return points;
  }

  final List<Point<int>> lower = <Point<int>>[];
  for (final p in points) {
    while (lower.length >= 2 &&
        _cross(lower[lower.length - 2], lower[lower.length - 1], p) <= 0) {
      lower.removeLast();
    }
    lower.add(p);
  }

  final List<Point<int>> upper = <Point<int>>[];
  for (int i = points.length - 1; i >= 0; i--) {
    final Point<int> p = points[i];
    while (upper.length >= 2 &&
        _cross(upper[upper.length - 2], upper[upper.length - 1], p) <= 0) {
      upper.removeLast();
    }
    upper.add(p);
  }

  lower.removeLast();
  upper.removeLast();
  return <Point<int>>[...lower, ...upper];
}

int _cross(Point<int> o, Point<int> a, Point<int> b) {
  return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
}

void _drawLine(
  img.Image image,
  int x0,
  int y0,
  int x1,
  int y1,
  int r,
  int g,
  int b,
) {
  int dx = (x1 - x0).abs();
  int sx = x0 < x1 ? 1 : -1;
  int dy = -(y1 - y0).abs();
  int sy = y0 < y1 ? 1 : -1;
  int err = dx + dy;

  while (true) {
    if (x0 >= 0 && y0 >= 0 && x0 < image.width && y0 < image.height) {
      image.setPixelRgba(x0, y0, r, g, b, 255);
    }
    if (x0 == x1 && y0 == y1) {
      break;
    }
    final int e2 = 2 * err;
    if (e2 >= dy) {
      err += dy;
      x0 += sx;
    }
    if (e2 <= dx) {
      err += dx;
      y0 += sy;
    }
  }
}

int _clampColor(int value) => value.clamp(0, 255);
