import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Consistent primary action button with built-in loading state.
///
/// Usage:
/// ```dart
/// AppButton(
///   label: 'Save',
///   onPressed: _saving ? null : _save,
///   loading: _saving,
/// )
/// ```
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool danger;
  final IconData? icon;
  final double? width;
  final ButtonSize size;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.danger = false,
    this.icon,
    this.width,
    this.size = ButtonSize.medium,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bgColor = danger ? AppColors.error : colorScheme.primary;
    final fgColor = Colors.white;

    final double height = switch (size) {
      ButtonSize.small => 36,
      ButtonSize.medium => 48,
      ButtonSize.large => 54,
    };
    final double fontSize = switch (size) {
      ButtonSize.small => 13,
      ButtonSize.medium => 15,
      ButtonSize.large => 16,
    };

    final isDisabled = onPressed == null || loading;

    Widget child = loading
        ? SizedBox(
            width: fontSize + 4,
            height: fontSize + 4,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(fgColor),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: fontSize + 2),
                const SizedBox(width: 6),
              ],
              Text(label, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600)),
            ],
          );

    return SizedBox(
      width: width ?? double.infinity,
      height: height,
      child: FilledButton(
        onPressed: isDisabled ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: fgColor,
          disabledBackgroundColor: bgColor.withAlpha(120),
          disabledForegroundColor: fgColor.withAlpha(180),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        child: child,
      ),
    );
  }
}

/// Secondary outlined variant.
class AppOutlinedButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final double? width;
  final ButtonSize size;

  const AppOutlinedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.width,
    this.size = ButtonSize.medium,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final double height = switch (size) {
      ButtonSize.small => 36,
      ButtonSize.medium => 48,
      ButtonSize.large => 54,
    };
    final double fontSize = switch (size) {
      ButtonSize.small => 13,
      ButtonSize.medium => 15,
      ButtonSize.large => 16,
    };

    final isDisabled = onPressed == null || loading;

    Widget child = loading
        ? SizedBox(
            width: fontSize + 4,
            height: fontSize + 4,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: fontSize + 2),
                const SizedBox(width: 6),
              ],
              Text(label, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600)),
            ],
          );

    return SizedBox(
      width: width ?? double.infinity,
      height: height,
      child: OutlinedButton(
        onPressed: isDisabled ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: colorScheme.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          side: BorderSide(color: isDisabled ? colorScheme.outline.withAlpha(80) : colorScheme.primary),
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        child: child,
      ),
    );
  }
}

enum ButtonSize { small, medium, large }
