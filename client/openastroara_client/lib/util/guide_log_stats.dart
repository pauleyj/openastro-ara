import 'guide_graph_stats.dart';
import 'phd2_guide_log.dart';

enum GuideAxis { ra, dec }

/// What the one-line verdict on the Guide Stats card is built from, as data:
/// the weaker (larger-RMS) axis, and the axis with a steady drift if any.
class GuideVerdictInputs {
  /// Null when there are no samples, or the two are about even: neither RMS
  /// is [kWeakerAxisRatio] times the other.
  final GuideAxis? weakerAxis;

  /// The axis whose least-squares drift over the range is at least its RMS
  /// ([kSteadyDriftRatio]); RA wins a tie. Null: no steady drift.
  final GuideAxis? steadyDriftAxis;
  const GuideVerdictInputs({this.weakerAxis, this.steadyDriftAxis});
}

/// An axis is the weaker one from this many times the other's RMS.
const double kWeakerAxisRatio = 1.25;

/// Drift counts as steady when the fitted line moves at least this many RMS
/// over the selected range.
const double kSteadyDriftRatio = 1.0;

/// A log range adds drift per minute and a verdict to the graph figures.
class GuideLogStats extends GuideGraphStats {
  final bool inArcsec;
  final double? raDriftPerMin;
  final double? decDriftPerMin;
  final double _span;

  // Drift needs the individual samples before the graph keeps only their summary.
  GuideLogStats._(super.errors, List<double> minutes, this.inArcsec)
    : _span = minutes.isEmpty ? 0 : minutes.last,
      raDriftPerMin = _slope(minutes, errors.ra),
      decDriftPerMin = _slope(minutes, errors.dec),
      super.fromSamples();

  static bool _counts(Phd2LogFrame f, bool includeSettling) =>
      !f.dither &&
      !f.starLost &&
      f.raPx != null &&
      f.decPx != null &&
      (includeSettling || !f.settling);

  /// The frames that count: not a dither or a lost star, nor a frame while the
  /// mount settles unless [includeSettling].
  static List<Phd2LogFrame> counted(
    List<Phd2LogFrame> frames, {
    bool includeSettling = false,
  }) => [
    for (final f in frames)
      if (_counts(f, includeSettling)) f,
  ];

  /// The figures of [frames] ([counted] says which count). A null
  /// [pixelScaleArcsec] gives px.
  static GuideLogStats compute(
    List<Phd2LogFrame> frames, {
    double? pixelScaleArcsec,
    bool includeSettling = false,
  }) {
    final k = pixelScaleArcsec ?? 1.0;
    final errors = GuideSamples();
    final minutes = <double>[];
    DateTime? start;
    for (final f in frames) {
      if (!_counts(f, includeSettling)) {
        errors.add(null, null);
        continue;
      }
      start ??= f.at;
      minutes.add(f.at.difference(start).inMicroseconds / 6e7);
      errors.add(f.raPx! * k, f.decPx! * k);
    }
    return GuideLogStats._(errors, minutes, pixelScaleArcsec != null);
  }

  GuideVerdictInputs get verdict {
    if (samples == 0) return const GuideVerdictInputs();
    final ra = rmsRa!, dec = rmsDec!;
    bool steady(double? drift, double rms) =>
        samples >= 3 &&
        drift != null &&
        drift.abs() * _span > 0 &&
        drift.abs() * _span >= kSteadyDriftRatio * rms;
    return GuideVerdictInputs(
      weakerAxis: ra > kWeakerAxisRatio * dec
          ? GuideAxis.ra
          : dec > kWeakerAxisRatio * ra
          ? GuideAxis.dec
          : null,
      steadyDriftAxis: steady(raDriftPerMin, ra)
          ? GuideAxis.ra
          : steady(decDriftPerMin, dec)
          ? GuideAxis.dec
          : null,
    );
  }

  /// Least-squares slope of y over x; null when x has no spread.
  static double? _slope(List<double> x, List<double> y) {
    final n = x.length;
    if (n < 2) return null;
    final mx = x.reduce((a, b) => a + b) / n;
    final my = y.reduce((a, b) => a + b) / n;
    var sxy = 0.0, sxx = 0.0;
    for (var i = 0; i < n; i++) {
      sxy += (x[i] - mx) * (y[i] - my);
      sxx += (x[i] - mx) * (x[i] - mx);
    }
    return sxx == 0 ? null : sxy / sxx;
  }
}
