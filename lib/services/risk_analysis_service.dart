import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/laporan_model.dart';

enum RiskTimePeriod { morning, afternoon, evening, night }

extension RiskTimePeriodLabel on RiskTimePeriod {
  String get label => switch (this) {
        RiskTimePeriod.morning => 'Pagi',
        RiskTimePeriod.afternoon => 'Siang',
        RiskTimePeriod.evening => 'Sore',
        RiskTimePeriod.night => 'Malam',
      };

  String get hours => switch (this) {
        RiskTimePeriod.morning => '05.00–10.59',
        RiskTimePeriod.afternoon => '11.00–15.59',
        RiskTimePeriod.evening => '16.00–18.59',
        RiskTimePeriod.night => '19.00–04.59',
      };

  bool contains(DateTime dateTime) {
    final hour = dateTime.toLocal().hour;
    return switch (this) {
      RiskTimePeriod.morning => hour >= 5 && hour < 11,
      RiskTimePeriod.afternoon => hour >= 11 && hour < 16,
      RiskTimePeriod.evening => hour >= 16 && hour < 19,
      RiskTimePeriod.night => hour >= 19 || hour < 5,
    };
  }

  static RiskTimePeriod forDateTime(DateTime dateTime) {
    final hour = dateTime.toLocal().hour;
    if (hour >= 5 && hour < 11) return RiskTimePeriod.morning;
    if (hour >= 11 && hour < 16) return RiskTimePeriod.afternoon;
    if (hour >= 16 && hour < 19) return RiskTimePeriod.evening;
    return RiskTimePeriod.night;
  }
}

enum RiskBand { noData, low, medium, high }

extension RiskBandStyle on RiskBand {
  String get label => switch (this) {
        RiskBand.noData => 'Data belum cukup',
        RiskBand.low => 'Indikasi rendah',
        RiskBand.medium => 'Indikasi sedang',
        RiskBand.high => 'Indikasi tinggi',
      };

  Color get color => switch (this) {
        RiskBand.noData => const Color(0xFF98A2B3),
        RiskBand.low => const Color(0xFF31966B),
        RiskBand.medium => const Color(0xFFE3A321),
        RiskBand.high => const Color(0xFFD94136),
      };
}

class RiskEstimate {
  final double score;
  final double density;
  final int reports;
  final int confirmations;

  const RiskEstimate({
    required this.score,
    required this.density,
    required this.reports,
    required this.confirmations,
  });

  RiskBand get band {
    if (reports == 0) return RiskBand.noData;
    if (score >= 67 && reports >= 3 && confirmations >= 2) {
      return RiskBand.high;
    }
    if (score >= 34) return RiskBand.medium;
    return RiskBand.low;
  }
}

/// Client-side KDE/CRI estimate for the first app iteration.
/// The 500 m bandwidth, 90-day half-life, four time windows, and equal CRI
/// weights follow the current thesis draft. Band limits are provisional and
/// should be calibrated with the thesis evaluation data.
class RiskAnalysisService {
  static const double bandwidthMeters = 500;
  static const double _halfLifeDays = 90;
  static const double _ln2 = 0.6931471805599453;
  static const Distance _distance = Distance();

  static RiskEstimate estimate({
    required LatLng point,
    required List<LaporanModel> reports,
    required RiskTimePeriod period,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    var density = 0.0;
    var severityTotal = 0.0;
    var recencyTotal = 0.0;
    var confidenceTotal = 0.0;
    var totalKernelWeight = 0.0;
    var reportCount = 0;
    var confirmations = 0;

    for (final report in reports) {
      final geo = report.geoPoint;
      if (geo == null || !period.contains(report.occurredAt)) continue;
      if (report.hoax > report.konfirmasi) continue;

      final reportPoint = LatLng(geo.latitude, geo.longitude);
      final distance = _distance.as(LengthUnit.Meter, point, reportPoint);
      if (distance > bandwidthMeters) continue;

      final normalizedDistance = distance / bandwidthMeters;
      // Truncated Gaussian kernel K(u) = exp(-u² / 2), for u <= 1.
      final kernel = math.exp(-0.5 * normalizedDistance * normalizedDistance);
      final ageDays = math.max(
        0.0,
        currentTime.difference(report.occurredAt).inMinutes / 1440.0,
      );
      final recency = math.exp(-_ln2 * ageDays / _halfLifeDays);
      final severity = _severity(report.kategori);
      final voteCount = report.konfirmasi + report.hoax;
      final confidence = voteCount == 0
          ? 0.4
          : (report.konfirmasi / voteCount).clamp(0.0, 1.0).toDouble();
      density += kernel;
      severityTotal += kernel * severity;
      recencyTotal += kernel * recency;
      confidenceTotal += kernel * confidence;
      totalKernelWeight += kernel;
      reportCount++;
      confirmations += report.konfirmasi;
    }

    if (reportCount == 0 || totalKernelWeight == 0) {
      return const RiskEstimate(
        score: 0,
        density: 0,
        reports: 0,
        confirmations: 0,
      );
    }

    final densityScore =
        (100 * (1 - math.exp(-density / 2.0))).clamp(0, 100).toDouble();
    final severityScore = 100 * severityTotal / totalKernelWeight;
    final timeScore = 100 * recencyTotal / totalKernelWeight;
    final validationScore = 100 * confidenceTotal / totalKernelWeight;
    var cri = (densityScore + severityScore + timeScore + validationScore) / 4;

    // A handful of fresh, unverified reports cannot mark a road as high risk.
    if (reportCount < 3 || confirmations < 2) {
      cri = math.min(cri, 66).toDouble();
    }

    return RiskEstimate(
      score: cri,
      density: density,
      reports: reportCount,
      confirmations: confirmations,
    );
  }

  static double _severity(String category) {
    switch (category.toLowerCase()) {
      case 'begal':
        return 1.0;
      case 'tawuran':
        return 0.8;
      case 'kecelakaan':
        return 0.6;
      default:
        return 0.4;
    }
  }
}
