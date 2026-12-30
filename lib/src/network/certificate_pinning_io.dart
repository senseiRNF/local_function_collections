import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';

/// Configures SHA-256 certificate pinning on [IOHttpClientAdapter].
void configureCertificatePinning(
  Dio dio,
  List<String> allowedSHAFingerprints, {
  List<String>? allowedHosts,
}) {
  if (dio.httpClientAdapter is IOHttpClientAdapter) {
    final cleanAllowedPins = allowedSHAFingerprints
        .map((pin) => pin.replaceAll(':', '').replaceAll(' ', '').toLowerCase())
        .toSet();

    final hostSet = allowedHosts?.map((h) => h.trim().toLowerCase()).toSet();

    (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
      final HttpClient client = HttpClient(
        context: SecurityContext(withTrustedRoots: false),
      );

      client
          .badCertificateCallback = (X509Certificate cert, String host, int port) {
        if (hostSet != null && !hostSet.contains(host.toLowerCase())) {
          assert(() {
            debugPrint(
              '⚠️ [LocalAPIsRequest] Host "$host" is not in allowedHosts: $hostSet',
            );
            return true;
          }());
          return false;
        }

        final Uint8List certBytes = cert.der;
        final Digest sha256Digest = sha256.convert(certBytes);
        final serverFingerprint = sha256Digest.toString().toLowerCase();

        if (cleanAllowedPins.contains(serverFingerprint)) {
          return true;
        }

        assert(() {
          debugPrint('⚠️ [LocalAPIsRequest] Certificate Pinning Mismatch!');
          debugPrint('Expected one of: $cleanAllowedPins');
          debugPrint('Received server fingerprint: $serverFingerprint');
          return true;
        }());

        return false;
      };

      return client;
    };
  }
}
