// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'preview_style.dart';

enum GlassTreatment {
  refractive,
  frosted,
  solid;

  static GlassTreatment resolve({
    required bool opaque,
    required GlassMode mode,
    required bool reduceMotion,
    required bool shaderSupported,
  }) {
    if (opaque || mode == GlassMode.solid) return solid;
    if (mode == GlassMode.automatic && shaderSupported && !reduceMotion) {
      return refractive;
    }
    return frosted;
  }
}

class GlassSurface extends StatefulWidget {
  const GlassSurface({super.key, required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface> {
  static final _program = ui.FragmentProgram.fromAsset(
    'shaders/navigation_glass.frag',
  );
  static final _blur = ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6);
  ui.ImageFilter? _refraction;
  ui.FragmentShader? _shader;
  double? _lensHeight;

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chrome = PreviewChrome.of(context);
    final treatment = GlassTreatment.resolve(
      opaque: chrome.opaque,
      mode: chrome.glassMode,
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      shaderSupported: ui.ImageFilter.isShaderFilterSupported,
    );
    const capsule = BorderRadius.all(Radius.circular(1024));
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final panel = CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    );
    final rim = CupertinoColors.opaqueSeparator.resolveFrom(context);
    final lensHeight = widget.height * MediaQuery.devicePixelRatioOf(context);

    return FutureBuilder(
      future: treatment == GlassTreatment.refractive ? _program : null,
      builder: (context, snapshot) {
        if (treatment == GlassTreatment.refractive &&
            snapshot.hasData &&
            lensHeight != _lensHeight) {
          final shader = _shader ??= snapshot.requireData.fragmentShader();
          shader.setFloat(2, lensHeight);
          _refraction = ui.ImageFilter.shader(
            shader,
            filterQuality: FilterQuality.low,
          );
          _lensHeight = lensHeight;
        }
        final solid = treatment == GlassTreatment.solid;
        final lens =
            treatment == GlassTreatment.refractive && _refraction != null;
        final tintOpacity = lens ? (dark ? 0.70 : 0.61) : (dark ? 0.82 : 0.76);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: capsule,
            boxShadow: [
              BoxShadow(
                color: CupertinoColors.black.withValues(
                  alpha: dark ? 0.32 : 0.12,
                ),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: capsule,
            child: BackdropFilter(
              enabled: !solid,
              filter: lens ? _refraction! : _blur,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: capsule,
                  border: Border.all(
                    color: rim.withValues(alpha: solid ? 1 : 0.55),
                  ),
                ),
                child: ColoredBox(
                  color: solid ? panel : panel.withValues(alpha: tintOpacity),
                  child: widget.child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
