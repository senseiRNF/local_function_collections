<!--
This README describes the package. If you publish this package to pub.dev,
this README's contents appear on the landing page for your package.

For information about how to write a good package README, see the guide for
[writing package pages](https://dart.dev/tools/pub/writing-package-pages).

For general information about developing packages, see the Dart guide for
[creating packages](https://dart.dev/guides/libraries/create-packages)
and the Flutter guide for
[developing packages and plugins](https://flutter.dev/to/develop-packages).
-->

# Local Function Collections

[![pub package](https://img.shields.io/pub/v/local_function_collections.svg)](https://pub.dev/packages/local_function_collections)
[![likes](https://img.shields.io/pub/likes/local_function_collections.svg)](https://pub.dev/packages/local_function_collections)
[![Flutter Platform](https://img.shields.io/badge/platform-flutter-lightgrey.svg)](https://flutter.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

A robust, production-ready helper utility package for Flutter that encapsulates standard workflows: advanced network requests, context-safe navigation, customized alert dialogs, and persistent encrypted secure storage.

---

## Features

| Category           | Class                 | Description                                                                                                                       |
|:-------------------|:----------------------|:----------------------------------------------------------------------------------------------------------------------------------|
| 🌐 **Networking**  | `LocalAPIsRequest`    | Unified HTTP client powered by Dio and automatic `FormData` construction for file uploads.                                        |
| 🛡️ **Storage**    | `LocalSecureStorage`  | Simple keychain/keystore encapsulation for reading, writing, and wiping highly sensitive encrypted key-value string data.         |
| 💬 **Dialogs**     | `LocalDialogFunction` | Adaptive pre-built alert interfaces (Material on Android, Cupertino on iOS/macOS) including context-safe Loaders, OK alerts, and Option Dialogs. |
| 🗺️ **Navigation** | `LocalRouteNavigator` | Simplified routing patterns including basic pushes, inline replacements, complete stack-resets, and parameterized pops.           |
| 🧩 **JSON Parsing** | `SafeJson`            | Resilient JSON parsing, type coercion, hybrid field extraction, and recursive fallback key lookup via `SafeJsonExtension`.       |

---

## Getting Started

Requires **Dart `^3.13.0`** and **Flutter `>=3.47.0`** (powered by `material_ui` and `cupertino_ui` for adaptive dialogs and routing).

### Installation

Add `local_function_collections` to your `pubspec.yaml` file:

```yaml
dependencies:
  local_function_collections: ^1.0.2
```

## Usage

You only need a single import statement to gain access to the entire utility pipeline:

```dart
import 'package:local_function_collections/local_function_collections.dart';
```

## 1. Network Request & Multi-File Upload (`LocalAPIsRequest`)

Execute network protocols (GET, POST, PUT, DELETE) with centralized error delegation seamlessly.

```dart
void makeNetworkCall(BuildContext context) async {
  final cancelToken = CancelToken();

  Response? response = await LocalAPIsRequest.submitRequest(
    requestType: RequestType.post,
    apisURL: "https://api.example.com/v1/upload",
    cancelToken: cancelToken,
    bodyData: {"category": "profile_pictures"},
    files: UploadFile(
      fileParameterName: "images",
      files: [File("/path/to/image1.png"), File("/path/to/image2.png")],
      isArrayKeyMethod: true, // Appends 'images[0]', 'images[1]' parameter structural keys
    ),
    errorHandler: (exception, stackTrace) {
      // Handles anomalies or non-200 Status Code responses safely inside the scope
      print("Network Anomaly Caught: $exception");
    },
  );

  if (response != null) {
    print("Payload received: ${response.data}");
  }
}
```

#### Managing Dio Interceptors

`Interceptor`, `InterceptorsWrapper`, `QueuedInterceptor`, `QueuedInterceptorsWrapper`, `LogInterceptor`, and handler types are re-exported directly from `local_function_collections`:

```dart
final authInterceptor = InterceptorsWrapper(
  onRequest: (options, handler) {
    options.headers['Authorization'] = 'Bearer <TOKEN>';
    handler.next(options);
  },
);

// Register interceptors globally
LocalAPIsRequest.addInterceptors([
  authInterceptor,
  LogInterceptor(),
]);

// Remove a single interceptor without clearing others
LocalAPIsRequest.removeInterceptor(authInterceptor);

// Or clear all interceptors on the shared Dio instance
LocalAPIsRequest.clearInterceptors();
```

### 2. Dialog Operations (`LocalDialogFunction`)

```dart
// Trigger an Information Alert
void showSuccessDialog() {
  LocalDialogFunction.okDialog(
    context: context,
    title: "Operation Successful",
    contentText: "Your preferences have been updated successfully.",
    contentAlign: TextAlign.center,
    onClose: () => print("Dialog dismissed"),
  );
}

// Trigger an Action Prompt Option
void onDeletePressed() {
  LocalDialogFunction.optionDialog(
    context: context,
    title: "Confirm Deletion",
    contentText: "Are you sure you want to purge this asset permanently?",
    acceptText: "Delete",
    declineText: "Cancel",
    onAccept: () => proceedDestruction(),
    onDecline: () => traceCancellation(),
  );
}
```

## 3. Encrypted Key-Value Persistence (`LocalSecureStorage`)

```dart
// Write Encrypted Session Tokens
Future<bool> onWriteAuth() async {
  bool result = await LocalSecureStorage.writeKey(key: "auth_token", data: "JWT_STRING");
  
  return result;
}

// Retrieve Protected Credentials Safely 
Future<String?> onReadAuth() async {
  String? secureToken = await LocalSecureStorage.readKey(key: "auth_token");
  
  return secureToken;
}

// Purge Selected Registry Entries
Future<bool> onDeleteAuth() async {
  bool result = await LocalSecureStorage.deleteKey(key: "auth_token");
  
  return result;
}

// Total Storage Wipeout
Future<bool> onClearKey() async {
  bool result = await LocalSecureStorage.clearKey();
  
  return result;
}
```

## 4. Contextual Route Navigation (`LocalRouteNavigator`)

```dart
// Standard Navigation Push
void openDetailPage() {
  LocalRouteNavigator.moveTo(
    context: context,
    target: const DetailScreen(),
    callbackFunction: (result) => processReturnedValue(result),
  );
}

// Destructive Linear Target Replacement
void onLoginSuccess() {
  LocalRouteNavigator.replaceWith(
    context: context, target: const DashboardView(),
  );
}

// Complete Navigation Stack Flush and Root Redirection
void onLogoutSuccess() {
  LocalRouteNavigator.redirectTo(
    context: context, target: const LoginView(),
  );
}

// Parameterized Stack Pop Closures
void onPopWithResult(bool? result) {
  LocalRouteNavigator.closeBack(
    context: context, callbackResult: result,
  );
}
```

## 5. Resilient JSON Parsing (`SafeJson` & `SafeJsonExtension`)

```dart
final payload = <String, dynamic>{
  'data': {
    'user': {'id': '1001', 'rating': '4.85', 'is_active': '1'},
  },
  'avatar': {'url': 'https://example.com/avatar.png'},
};

// Safely coerce types and search nested wrapper keys
final int? id = payload.getSafeInt(['user_id', 'id']); // 1001
final double? rating = payload.getSafeDouble('rating'); // 4.85
final bool? isActive = payload.getSafeBool('is_active'); // true
final String? avatarUrl = payload.getSafeStringOrMapValue('avatar', 'url');

// Configurable strictness, rounding, and diagnostic error hooks
SafeJson.onError = (err) => debugPrint('${err.context}: ${err.error}');
final int? exactTotal = SafeJson.parseInt('12.50', mode: SafeIntMode.exact); // null
final bool? strictFlag = SafeJson.parseBool('n', allowSingleLetter: false); // null
final List<int> ids = SafeJson.optList<int>(
  payload['items'],
  (item) => item.getSafeInt('id') ?? 0,
  strict: false,
  onError: (err) => debugPrint('Skipped item: ${err.error}'),
);
```

> **Note:** `findKey` searches root keys and known wrapper keys (`SafeJson.defaultWrappers`) by default (`searchArbitraryMaps: false`) to prevent false-positive collisions with unrelated nested entities. Pass `searchArbitraryMaps: true` when deep arbitrary-map traversal is intentionally needed.

## Technical Details & Architecture

Iterable TCP Lifecycle Performance: LocalAPIsRequest uses a unified, static shared Dio instance under the hood. This ensures connection reuse via connection pools, saving system memory and accelerating subsequent handshakes.
Asynchronous Lifecycle Gap Protections: Dialog closures and network dispatches respect stateful attachment checking (Widget.mounted), guarding your runtime stack against thread safety alerts or memory leakage crashes.

## Additional information

Contributions, feature extensions, and architectural critiques are highly welcome. Feel free to connect or log technical feedback via our official touchpoints:

Instagram: @raznovrnf 
email: novian.shatter@gmail.com.

Developed with 💙 by Razy Novian. Licensed under the MIT License.
