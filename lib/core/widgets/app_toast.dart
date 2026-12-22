import 'package:flutter/material.dart';

/// Displays a theme-matched, short-lived, swipe-dismissible SnackBar that never
/// stacks up or stays stuck on screen (even when an action button is present).
void showAppToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  showAppToastWithMessenger(
    messenger,
    message,
    actionLabel: actionLabel,
    onAction: onAction,
    duration: duration,
  );
}

void showAppToastWithMessenger(
  ScaffoldMessengerState messenger,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
        duration:
            duration ??
            (actionLabel != null
                ? const Duration(milliseconds: 2800)
                : const Duration(milliseconds: 1800)),
        persist: false,
        dismissDirection: DismissDirection.horizontal,
        action: actionLabel != null && onAction != null
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
    );
}
