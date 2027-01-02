import 'dart:collection';
import 'dart:math' as math;

import '../state/guider/guide_step_state.dart';

/// Paired guide errors in one unit. A missing or excluded frame breaks the
/// pair for RA oscillation, even though it contributes no error sample.
class GuideSamples {
  final _ra = <double>[];
  final _dec = <double>[];
  List<double> get ra => UnmodifiableListView(_ra);
  List<double> get dec => UnmodifiableListView(_dec);
  double? _previousRa;
  int _flips = 0, _pairs = 0;

  void add(double? x, double? y) {
    if (x == null || y == null) {
      _previousRa = null;
      return;
    }
    _ra.add(x);
    _dec.add(y);
    if (_previousRa case final previous?) {
      _pairs++;
      if (x * previous < 0) _flips++;
    }
    _previousRa = x;
  }

  double? get raOscIndex => _pairs == 0 ? null : _flips / _pairs;
}

/// The live graph and Guide Stats use the same population variance as
/// GuiderService.ComputeRms. Peaks still measure distance from the lock point.
class GuideGraphStats {
  final int samples;
  final double? raOscIndex;
  final _Axis? _ra, _dec;

  GuideGraphStats.fromSamples(GuideSamples errors)
    : samples = errors._ra.length,
      raOscIndex = errors.raOscIndex,
      _ra = _Axis.of(errors._ra),
      _dec = _Axis.of(errors._dec);

  double? get rmsRa => _ra?.rms;
  double? get rmsDec => _dec?.rms;
  double? get peakRa => _ra?.peak;
  double? get peakDec => _dec?.peak;
  double? get rmsTotal =>
      samples == 0 ? null : math.sqrt(_ra!.variance + _dec!.variance);

  /// Show a displacement only once three frames give a baseline and the
  /// distance of their mean from the lock point exceeds the scatter.
  double? get lockOffset {
    if (samples < 3) return null;
    final x = _ra!.mean, y = _dec!.mean;
    final offset = math.sqrt(x * x + y * y);
    return offset > rmsTotal! ? offset : null;
  }

  static GuideGraphStats compute(
    Iterable<GuideStep> visible,
    (double? ra, double? dec) Function(GuideStep) pick,
  ) {
    final errors = GuideSamples();
    for (final step in visible) {
      final (ra, dec) = pick(step);
      errors.add(ra, dec);
    }
    return GuideGraphStats.fromSamples(errors);
  }
}

class _Axis {
  final double mean, variance, peak;
  const _Axis(this.mean, this.variance, this.peak);

  double get rms => math.sqrt(variance);

  static _Axis? of(List<double> values) {
    if (values.isEmpty) return null;
    final mean = values.reduce((a, b) => a + b) / values.length;
    var squares = 0.0, peak = 0.0;
    for (final v in values) {
      squares += (v - mean) * (v - mean);
      peak = math.max(peak, v.abs());
    }
    return _Axis(mean, squares / values.length, peak);
  }
}
