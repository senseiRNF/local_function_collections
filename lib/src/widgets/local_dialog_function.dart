import 'package:dio/dio.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class LocalDialogFunction {
  static final Expando<List<Route<dynamic>>> _activeLoadingRoutes =
      Expando<List<Route<dynamic>>>('activeLoadingRoutes');
  static final Expando<bool> _programmaticDismissRoutes = Expando<bool>(
    'programmaticDismissRoutes',
  );

  /// Determines whether the current platform should use Cupertino style (iOS / macOS).
  static bool _isCupertino(BuildContext context) {
    TargetPlatform platform;
    try {
      platform = Theme.of(context).platform;
    } catch (_) {
      platform = defaultTargetPlatform;
    }
    return platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  }

  /// Dismiss a previously opened loading dialog safely.
  ///
  /// Only dismisses an active loading dialog opened by [loadingDialog] so that
  /// calling this after user cancellation or widget unmount will not pop an
  /// unintended route.
  static void dismissLoadingDialog(BuildContext context, [dynamic result]) {
    if (!context.mounted) return;

    final NavigatorState? rootNavigator = Navigator.maybeOf(
      context,
      rootNavigator: true,
    );
    final NavigatorState? localNavigator = Navigator.maybeOf(context);

    NavigatorState? targetNavigator;
    Route<dynamic>? targetRoute;

    for (final candidate in [rootNavigator, localNavigator]) {
      if (candidate == null) continue;
      final routes = _activeLoadingRoutes[candidate];
      if (routes == null || routes.isEmpty) continue;
      for (int i = routes.length - 1; i >= 0; i--) {
        if (routes[i].isActive) {
          targetNavigator = candidate;
          targetRoute = routes[i];
          break;
        }
      }
      if (targetRoute != null) break;
    }

    if (targetNavigator == null || targetRoute == null) return;

    _programmaticDismissRoutes[targetRoute] = true;
    if (targetRoute.isCurrent) {
      if (result != null) {
        targetNavigator.pop(result);
      } else {
        targetNavigator.pop();
      }
    } else {
      targetNavigator.removeRoute(targetRoute);
    }
  }

  /// OK Dialog
  ///
  /// Displays an adaptive alert dialog:
  /// * On iOS / macOS: Renders a [CupertinoAlertDialog] using [showCupertinoDialog].
  /// * On Android / others: Renders a Material [AlertDialog] using [showDialog].
  ///
  /// Parameters:
  /// * [context] (Required): BuildContext required for dialog functions.
  /// * [title] (Optional): Title displayed at the top of the alert dialog.
  /// * [contentText] (Required): Text body of the alert dialog.
  /// * [onClose] (Optional): Callback function executed after the dialog is closed.
  /// * [contentAlign] (Optional): Alignment for the content text.
  /// * [barrierDismissible] (Optional): Whether tapping outside the dialog dismisses it. Default is true.
  /// * [okText] (Optional): Label for the OK button. Default is "OK".
  static Future<void> okDialog({
    required BuildContext context,
    String? title,
    required String contentText,
    VoidCallback? onClose,
    TextAlign? contentAlign,
    bool barrierDismissible = true,
    String okText = "OK",
  }) async {
    final bool useCupertino = _isCupertino(context);

    if (useCupertino) {
      await showCupertinoDialog(
        context: context,
        barrierDismissible: barrierDismissible,
        builder: (dialogContext) {
          return CupertinoAlertDialog(
            title: title != null ? Text(title) : null,
            content: Text(
              contentText,
              textAlign: contentAlign ?? TextAlign.center,
            ),
            actions: [
              CupertinoDialogAction(
                isDefaultAction: true,
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(okText),
              ),
            ],
          );
        },
      );
    } else {
      await showDialog(
        context: context,
        barrierDismissible: barrierDismissible,
        builder: (dialogContext) {
          return AlertDialog(
            title: title != null ? Text(title) : null,
            content: Text(
              contentText,
              textAlign: contentAlign ?? TextAlign.start,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(okText),
              ),
            ],
          );
        },
      );
    }

    onClose?.call();
  }

  /// Option Dialog
  ///
  /// Displays an adaptive alert dialog with two choice buttons:
  /// * On iOS / macOS: Renders a [CupertinoAlertDialog] using [showCupertinoDialog].
  /// * On Android / others: Renders a Material [AlertDialog] using [showDialog].
  ///
  /// Returns `true` if accepted, `false` if declined, or `null` if dismissed.
  ///
  /// Parameters:
  /// * [context] (Required): BuildContext required for dialog functions.
  /// * [title] (Optional): Title displayed at the top of the alert dialog.
  /// * [contentText] (Required): Text body of the alert dialog.
  /// * [declineText] (Optional): Label for the decline button. Default is "No".
  /// * [acceptText] (Optional): Label for the accept button. Default is "Yes".
  /// * [onDecline] (Optional): Callback function executed when declined.
  /// * [onAccept] (Optional): Callback function executed when accepted.
  /// * [contentAlign] (Optional): Alignment for the content text.
  /// * [barrierDismissible] (Optional): Whether tapping outside dismisses the dialog. Default is true.
  static Future<bool?> optionDialog({
    required BuildContext context,
    String? title,
    required String contentText,
    String? declineText,
    String? acceptText,
    VoidCallback? onDecline,
    VoidCallback? onAccept,
    TextAlign? contentAlign,
    bool barrierDismissible = true,
  }) async {
    final bool useCupertino = _isCupertino(context);
    final String noText = declineText ?? "No";
    final String yesText = acceptText ?? "Yes";

    final bool? result;
    if (useCupertino) {
      result = await showCupertinoDialog<bool>(
        context: context,
        barrierDismissible: barrierDismissible,
        builder: (dialogContext) {
          return CupertinoAlertDialog(
            title: title != null ? Text(title) : null,
            content: Text(
              contentText,
              textAlign: contentAlign ?? TextAlign.center,
            ),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(noText),
              ),
              CupertinoDialogAction(
                isDefaultAction: true,
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(yesText),
              ),
            ],
          );
        },
      );
    } else {
      result = await showDialog<bool>(
        context: context,
        barrierDismissible: barrierDismissible,
        builder: (dialogContext) {
          return AlertDialog(
            title: title != null ? Text(title) : null,
            content: Text(
              contentText,
              textAlign: contentAlign ?? TextAlign.center,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(noText),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(yesText),
              ),
            ],
          );
        },
      );
    }

    if (result == true) {
      onAccept?.call();
    } else if (result == false) {
      onDecline?.call();
    }

    return result;
  }

  /// Loading Dialog
  ///
  /// Displays an adaptive, non-interruptible (or cancellable) loading dialog:
  /// * On iOS / macOS: Renders [CupertinoAlertDialog] with [CupertinoActivityIndicator].
  /// * On Android / others: Renders Material [AlertDialog] with [CircularProgressIndicator].
  ///
  /// To close this dialog programmatically without cancelling the [cancellationToken],
  /// call [dismissLoadingDialog] or `Navigator.of(context).pop("completed")`.
  ///
  /// Parameters:
  /// * [context] (Required): BuildContext required for dialog functions.
  /// * [contentText] (Optional): Text displayed above the progress spinner. Default is "Loading data, please wait...".
  /// * [contentAlign] (Optional): Alignment of content text.
  /// * [cancellationToken] (Optional): If provided, allows user to dismiss the dialog which automatically cancels this token.
  /// * [canPop] (Optional): Explicitly allow or disallow back navigation. Default is false unless [cancellationToken] is supplied.
  static Future<T?> loadingDialog<T>({
    required BuildContext context,
    String? contentText,
    TextAlign? contentAlign,
    CancelToken? cancellationToken,
    bool? canPop,
  }) async {
    final bool dismissible = canPop ?? (cancellationToken != null);
    final bool useCupertino = _isCupertino(context);
    final String loadingText = contentText ?? "Loading data, please wait...";
    final NavigatorState navigator = Navigator.of(context, rootNavigator: true);

    Widget buildLoadingContent() {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            loadingText,
            textAlign:
                contentAlign ??
                (useCupertino ? TextAlign.center : TextAlign.start),
          ),
          const SizedBox(height: 10.0),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                useCupertino
                    ? const CupertinoActivityIndicator(radius: 14.0)
                    : const CircularProgressIndicator(),
              ],
            ),
          ),
        ],
      );
    }

    Widget buildDialog(BuildContext dialogContext) {
      final Route<dynamic>? route = ModalRoute.of(dialogContext);
      if (route != null) {
        final List<Route<dynamic>> routes = _activeLoadingRoutes[navigator] ??=
            [];
        if (!routes.contains(route)) {
          routes.add(route);
        }
      }

      final Widget dialog = useCupertino
          ? CupertinoAlertDialog(content: buildLoadingContent())
          : AlertDialog(content: buildLoadingContent());

      return PopScope(
        canPop: dismissible,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) {
            if (route != null) {
              _activeLoadingRoutes[navigator]?.remove(route);
            }
            final bool dismissedProgrammatically =
                (route != null &&
                    (_programmaticDismissRoutes[route] ?? false)) ||
                result == "completed";
            if (!dismissedProgrammatically &&
                cancellationToken != null &&
                !cancellationToken.isCancelled) {
              cancellationToken.cancel();
            }
          }
        },
        child: dialog,
      );
    }

    if (useCupertino) {
      return await showCupertinoDialog<T>(
        context: context,
        barrierDismissible: dismissible,
        builder: buildDialog,
      );
    } else {
      return await showDialog<T>(
        context: context,
        barrierDismissible: dismissible,
        builder: buildDialog,
      );
    }
  }
}
