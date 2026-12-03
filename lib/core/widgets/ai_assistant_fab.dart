import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../theme/app_theme.dart';

/// Monochrome AetherUI floating trigger for opening the Attendify AI Assistant.
class AiAssistantFab extends StatefulWidget {
  const AiAssistantFab({
    super.key = const ValueKey<String>('ai-assistant-fab'),
    required this.onPressed,
    this.tooltip = 'Ask Attendify AI Assistant',
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  State<AiAssistantFab> createState() => _AiAssistantFabState();
}

class _AiAssistantFabState extends State<AiAssistantFab> {
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final compactOnly = screenWidth < 360 || textScale >= 1.5;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      enabled: true,
      label: widget.tooltip,
      onTap: widget.onPressed,
      child: Tooltip(
        message: widget.tooltip,
        child: FocusableActionDetector(
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed();
                return null;
              },
            ),
          },
          mouseCursor: SystemMouseCursors.click,
          child: GestureDetector(
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: AnimatedScale(
              scale: !reduceMotion && _pressed ? 0.97 : 1.0,
              duration: reduceMotion ? Duration.zero : d.interactionDuration,
              child: Container(
                constraints: BoxConstraints(
                  minWidth: d.minimumTarget,
                  minHeight: d.minimumTarget,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: compactOnly ? 14 : d.md,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: d.primary,
                  borderRadius: BorderRadius.circular(d.radiusPill),
                  border: Border.all(
                    color: _focused ? d.ring : d.border,
                    width: _focused ? 2 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: d.authDark.withValues(alpha: d.isDark ? 0.32 : 0.14),
                      offset: const Offset(0, 6),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.sparkles,
                      size: 18,
                      weight: 300,
                      color: d.primaryForeground,
                    ),
                    if (!compactOnly) ...[
                      SizedBox(width: d.sm),
                      Text(
                        'Ask AI',
                        style: d.body.copyWith(
                          color: d.primaryForeground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
