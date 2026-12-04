import 'package:dio/dio.dart';

/// No-op certificate pinning implementation for non-IO platforms (e.g. Web).
void configureCertificatePinning(
  Dio dio,
  List<String> allowedSHAFingerprints, {
  List<String>? allowedHosts,
}) {}
