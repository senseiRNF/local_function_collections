import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'package:local_function_collections/src/models/upload_file.dart';
import 'package:local_function_collections/src/network/certificate_pinning_stub.dart'
    if (dart.library.io) 'package:local_function_collections/src/network/certificate_pinning_io.dart';
import 'package:local_function_collections/src/utils/local_typedefs.dart';

class LocalAPIsRequest {
  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  /// Direct access to the underlying [Dio] instance.
  static Dio get dio => _dio;

  /// Setup Certificate Pinning
  ///
  /// Enables SSL/TLS certificate pinning using SHA-256 fingerprints to protect
  /// against Man-In-The-Middle (MITM) attacks.
  ///
  /// Parameters:
  /// * [allowedSHAFingerprints] (Required): SHA-256 fingerprints of valid leaf certificates.
  ///   Colons and spaces are automatically stripped and normalized to lowercase.
  /// * [allowedHosts] (Optional): List of allowed hostnames (e.g. `['api.example.com']`).
  ///   If supplied, certificates will only be accepted when connecting to these hosts.
  static void setupCertificatePinning(
    List<String> allowedSHAFingerprints, {
    List<String>? allowedHosts,
  }) {
    if (kIsWeb) return;

    configureCertificatePinning(
      _dio,
      allowedSHAFingerprints,
      allowedHosts: allowedHosts,
    );
  }

  /// Adds a list of Interceptors to the Dio instance.
  static void addInterceptors(List<Interceptor> interceptors) {
    _dio.interceptors.addAll(interceptors);
  }

  /// Removes a specific [Interceptor] from the Dio instance.
  ///
  /// Returns `true` if the interceptor was found and removed, `false` otherwise.
  static bool removeInterceptor(Interceptor interceptor) {
    return _dio.interceptors.remove(interceptor);
  }

  /// Clears all interceptors from the Dio instance.
  static void clearInterceptors() {
    _dio.interceptors.clear();
  }

  /// Submit Request
  ///
  /// Handles a network request using Dio.
  ///
  /// Parameters:
  /// * [requestType] (Required): GET, POST, PUT, PATCH, or DELETE.
  /// * [apisURL] (Required): Target API endpoint URL.
  /// * [headerRequest] (Optional): HTTP headers map.
  /// * [parameters] (Optional): Query parameters.
  /// * [bodyData] (Optional): Request body data.
  /// * [connectionTimeoutInSecond] (Optional): Timeout in seconds to establish connection.
  /// * [sendTimeoutInSecond] (Optional): Timeout in seconds for sending request payload.
  /// * [receiveTimeoutInSecond] (Optional): Timeout in seconds for receiving response data.
  /// * [usePreserveHeaderCase] (Optional): Preserve original header casing.
  /// * [cancelToken] (Optional): Dio CancelToken for cancelling the request.
  /// * [errorHandler] (Optional): Custom error handler callback.
  /// * [files] (Optional): [UploadFile] for multipart file uploads (supports POST, PUT, and PATCH).
  /// * [withCredentials] (Optional): Enable credentials flag for web requests.
  /// * [responseType] (Optional): Customize Dio response format (JSON, bytes, plain, stream).
  /// * [contentType] (Optional): Custom Content-Type header.
  static Future<Response<T>?> submitRequest<T>({
    required RequestType requestType,
    required String apisURL,
    Map<String, dynamic>? headerRequest,
    Map<String, dynamic>? parameters,
    dynamic bodyData,
    int? connectionTimeoutInSecond,
    int? sendTimeoutInSecond,
    int? receiveTimeoutInSecond,
    bool? usePreserveHeaderCase,
    CancelToken? cancelToken,
    HttpErrorHandler? errorHandler,
    UploadFile? files,
    bool withCredentials = false,
    ResponseType? responseType,
    String? contentType,
  }) async {
    final Options requestOption = Options(
      headers: headerRequest,
      preserveHeaderCase: usePreserveHeaderCase,
      connectTimeout: connectionTimeoutInSecond != null
          ? Duration(seconds: connectionTimeoutInSecond)
          : _dio.options.connectTimeout,
      sendTimeout: sendTimeoutInSecond != null
          ? Duration(seconds: sendTimeoutInSecond)
          : (connectionTimeoutInSecond != null
              ? Duration(seconds: connectionTimeoutInSecond)
              : _dio.options.sendTimeout),
      receiveTimeout: receiveTimeoutInSecond != null
          ? Duration(seconds: receiveTimeoutInSecond)
          : _dio.options.receiveTimeout,
      extra: {
        'withCredentials': withCredentials,
      },
      responseType: responseType,
      contentType: contentType,
    );

    Response<T>? response;

    try {
      dynamic requestData = bodyData;

      final bool hasFiles = files != null &&
          ((!kIsWeb && files.files.isNotEmpty) || files.rawFiles.isNotEmpty);

      final bool canHaveFiles = requestType == RequestType.post ||
          requestType == RequestType.put ||
          requestType == RequestType.patch;

      if (canHaveFiles && hasFiles) {
        requestData = await _buildFormData(
          files,
          bodyData is Map<String, dynamic> ? bodyData : null,
        );
      }

      switch (requestType) {
        case RequestType.get:
          response = await _dio.get<T>(
            apisURL,
            options: requestOption,
            queryParameters: parameters,
            cancelToken: cancelToken,
          );
          break;
        case RequestType.post:
          response = await _dio.post<T>(
            apisURL,
            options: requestOption,
            queryParameters: parameters,
            data: requestData,
            cancelToken: cancelToken,
          );
          break;
        case RequestType.put:
          response = await _dio.put<T>(
            apisURL,
            options: requestOption,
            queryParameters: parameters,
            data: requestData,
            cancelToken: cancelToken,
          );
          break;
        case RequestType.patch:
          response = await _dio.patch<T>(
            apisURL,
            options: requestOption,
            queryParameters: parameters,
            data: requestData,
            cancelToken: cancelToken,
          );
          break;
        case RequestType.delete:
          response = await _dio.delete<T>(
            apisURL,
            options: requestOption,
            queryParameters: parameters,
            data: bodyData,
            cancelToken: cancelToken,
          );
          break;
      }
    } on DioException catch (err, stackTrace) {
      if (err.type == DioExceptionType.cancel) {
        return _castErrorResponse<T>(err.response);
      }

      if (errorHandler != null) {
        errorHandler(err, stackTrace);
      }

      response = _castErrorResponse<T>(err.response);
    } catch (e) {
      rethrow;
    }

    return response;
  }

  static Response<T>? _castErrorResponse<T>(Response<dynamic>? errorResponse) {
    if (errorResponse == null) return null;
    if (errorResponse is Response<T>) return errorResponse;

    final dynamic data = errorResponse.data;
    if (data is T?) {
      return Response<T>(
        data: data,
        requestOptions: errorResponse.requestOptions,
        statusCode: errorResponse.statusCode,
        statusMessage: errorResponse.statusMessage,
        isRedirect: errorResponse.isRedirect,
        redirects: errorResponse.redirects,
        extra: errorResponse.extra,
        headers: errorResponse.headers,
      );
    }

    return null;
  }

  static Future<FormData> _buildFormData(
    UploadFile files,
    Map<String, dynamic>? bodyData,
  ) async {
    final mergedData = Map<String, dynamic>.from(bodyData ?? {});
    final List<MultipartFile> allMultipartFiles = [];

    if (files.rawFiles.isNotEmpty) {
      allMultipartFiles.addAll(files.rawFiles);
    }

    if (!kIsWeb && files.files.isNotEmpty) {
      for (final file in files.files) {
        allMultipartFiles.add(await MultipartFile.fromFile(file.path));
      }
    }

    if (files.isSingleFile && allMultipartFiles.isNotEmpty) {
      mergedData[files.fileParameterName] = allMultipartFiles.first;
    } else if (files.isArrayKeyMethod) {
      mergedData.addEntries(
        allMultipartFiles.asMap().entries.map((entry) => MapEntry(
              "${files.fileParameterName}[${entry.key}]",
              entry.value,
            )),
      );
    } else if (allMultipartFiles.isNotEmpty) {
      mergedData[files.fileParameterName] = allMultipartFiles;
    }

    return FormData.fromMap(mergedData);
  }
}
