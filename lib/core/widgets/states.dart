import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_theme.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator.adaptive(),
            if (message != null) ...[
              const SizedBox(height: 12),
              Text(message!, style: TextStyle(color: context.secondaryLabel)),
            ],
          ],
        ),
      );
}

class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 52, color: context.secondaryLabel),
              const SizedBox(height: 14),
              Text(title,
                  textAlign: TextAlign.center, style: context.text.titleMedium),
              if (message != null) ...[
                const SizedBox(height: 6),
                Text(message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.secondaryLabel)),
              ],
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      );
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyView(
        icon: Icons.error_outline_rounded,
        title: 'Something went wrong',
        message: friendlyError(error),
        action: onRetry == null
            ? null
            : OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      );
}

/// Renders an [AsyncValue] with consistent loading / error states.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.data,
    this.onRetry,
    this.loadingMessage,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;
  final String? loadingMessage;

  @override
  Widget build(BuildContext context) => value.when(
        data: data,
        loading: () => LoadingView(message: loadingMessage),
        error: (e, _) => ErrorView(error: e, onRetry: onRetry),
      );
}

String friendlyError(Object e) {
  final s = e.toString();
  if (s.contains('permission-denied') || s.contains('PERMISSION_DENIED')) {
    return 'You don\'t have permission for this yet. Complete verification or try again later.';
  }
  if (s.contains('network') || s.contains('unavailable')) {
    return 'Network problem — check your connection.';
  }
  final cleaned = s
      .replaceFirst(RegExp(r'^\[[^\]]+\]\s*'), '')
      .replaceFirst('Exception: ', '');
  return cleaned.length > 220 ? '${cleaned.substring(0, 220)}…' : cleaned;
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? AppColors.red : null,
    ));
}

/// Grouped inset section (iOS Settings style).
class GroupedSection extends StatelessWidget {
  const GroupedSection({super.key, this.title, required this.children, this.footer});
  final String? title;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Text(title!.toUpperCase(),
                    style: context.text.labelSmall
                        ?.copyWith(color: context.secondaryLabel, letterSpacing: 0.4)),
              ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: children),
            ),
            if (footer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Text(footer!,
                    style: context.text.bodySmall?.copyWith(color: context.secondaryLabel)),
              ),
          ],
        ),
      );
}
