import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import '../app_design_scope.dart';
import '../tokens.dart';
import 'art_slot.dart';

class HubScope extends StatelessWidget {
  const HubScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppDarkScope(
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme.bodyMedium;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: DefaultTextStyle(
              style: (text ?? const TextStyle()).copyWith(
                color: HubPalette.onHub,
              ),
              child: IconTheme(
                data: const IconThemeData(color: HubPalette.onHub),
                child: Stack(
                  fit: StackFit.expand,
                  children: [const HubBackdrop(), child],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class HubBackdrop extends StatelessWidget {
  const HubBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    const slot = ArtSlots.backdropHub;
    return RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: ColoredBox(
            color: HubPalette.backdropBottom,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = math.max(
                  constraints.maxWidth,
                  constraints.maxHeight * slot.width / slot.height,
                );
                final decodeWidth =
                    (width * MediaQuery.devicePixelRatioOf(context))
                        .ceil()
                        .clamp(
                          1,
                          math.min(slot.width, AppSizes.hubBackdropDecodeMax),
                        )
                        .toInt();
                return Image.asset(
                  slot.assetPath,
                  key: const ValueKey('hub-backdrop-image'),
                  fit: BoxFit.cover,
                  cacheWidth: decodeWidth,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stack) =>
                      const SizedBox.expand(),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
