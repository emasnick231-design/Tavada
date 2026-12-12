import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/extensions/context_x.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/features/profile/presentation/bloc/profile_photo_cubit.dart';
import 'package:tavada_eats/gen/assets.gen.dart';
import 'package:tavada_eats/shared/widgets/widgets.dart';

/// Hero tag shared by the Profile tab's avatar and this screen's preview.
const String profileAvatarHeroTag = 'profile-avatar';

/// Opens the photo picker. Overridable in tests (no platform picker there).
typedef PhotoPicker = Future<String?> Function(ImageSource source);

Future<String?> _systemPicker(ImageSource source) async =>
    (await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 92,
      preferredCameraDevice: CameraDevice.front,
    ))?.path;

/// "Profile photo": see the current photo, pick a new one from the library
/// or camera, frame it in a circle, or go back to the default avatar.
class ProfilePhotoPage extends StatelessWidget {
  const ProfilePhotoPage({super.key, this.picker = _systemPicker});

  final PhotoPicker picker;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      // The session gets the new photo even if the customer leaves this
      // screen while it is saving (SessionCubit ignores another account).
      create: (_) => ProfilePhotoCubit(
        sl(),
        onSaved: context.read<SessionCubit>().updateUser,
      ),
      child: _ProfilePhotoView(picker: picker),
    );
  }
}

class _ProfilePhotoView extends StatelessWidget {
  const _ProfilePhotoView({required this.picker});

  final PhotoPicker picker;

  Future<void> _pick(BuildContext context, ImageSource source) async {
    final cubit = context.read<ProfilePhotoCubit>();
    final String? path;
    try {
      path = await picker(source);
    } on PlatformException {
      // Permission denied, or no camera (simulator).
      if (context.mounted) {
        AppToast.show(
          context,
          context.l10n.profilePhotoAccessDenied,
          type: ToastType.error,
        );
      }
      return;
    }
    if (path != null && !cubit.isClosed) cubit.picked(path);
  }

  Future<void> _remove(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<ProfilePhotoCubit>();
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.profilePhotoRemoveTitle,
      message: l10n.profilePhotoRemoveMessage,
      confirmLabel: l10n.commonRemove,
      isDestructive: true,
    );
    if (confirmed) await cubit.remove();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocConsumer<ProfilePhotoCubit, ProfilePhotoState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: (context, state) {
        if (state.status.isSuccess) {
          Haptics.success();
          AppToast.show(
            context,
            state.change == PhotoChange.removed
                ? l10n.profilePhotoRemoved
                : l10n.profilePhotoUpdated,
            type: ToastType.success,
          );
        } else if (state.status.isFailure) {
          Haptics.error();
          AppToast.show(
            context,
            state.failure?.localizedMessage(l10n) ?? l10n.errorUnexpected,
            type: ToastType.error,
          );
        }
      },
      builder: (context, state) {
        final picked = state.pickedPath;
        return PopScope(
          // Back while framing returns to the overview, not the profile.
          canPop: picked == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) context.read<ProfilePhotoCubit>().cancelFraming();
          },
          child: AppScaffold(
            body: SafeArea(
              child: AnimatedSwitcher(
                duration: AppDurations.normal,
                switchInCurve: AppCurves.standard,
                switchOutCurve: AppCurves.standard,
                child: picked == null
                    ? _Overview(
                        key: const ValueKey('overview'),
                        onChoose: () => _pick(context, ImageSource.gallery),
                        onTake: () => _pick(context, ImageSource.camera),
                        onRemove: () => _remove(context),
                        removing: state.status.isSubmitting,
                      )
                    : _Framer(
                        key: ValueKey(picked),
                        path: picked,
                        saving: state.status.isSubmitting,
                        onChooseAnother: () =>
                            _pick(context, ImageSource.gallery),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The current photo, large, with the ways to change it.
class _Overview extends StatelessWidget {
  const _Overview({
    required this.onChoose,
    required this.onTake,
    required this.onRemove,
    required this.removing,
    super.key,
  });

  final VoidCallback onChoose;
  final VoidCallback onTake;
  final VoidCallback onRemove;
  final bool removing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final avatar = context.select<SessionCubit, String?>(
      (c) => c.state.user?.avatarUrl,
    );
    final parrot = Assets.images.avatars.parrot.path;
    final hasPhoto = avatar != null && avatar.isNotEmpty && avatar != parrot;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.lg,
        AppSpacing.gutter,
        AppSpacing.xxl,
      ),
      children: [
        const Align(alignment: Alignment.centerLeft, child: AppBackButton()),
        const SizedBox(height: AppSpacing.xl),
        Text(
          l10n.profilePhotoTitle,
          style: AppTypography.headlineMedium,
        ).entrance(),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.profilePhotoSubtitle,
          style: AppTypography.bodyMedium.copyWith(
            color: colors.textSecondary,
          ),
        ).entrance(index: 1),
        const SizedBox(height: AppSpacing.xxl),
        Center(
          child: _PhotoRing(
            child: AppAvatar(
              imageUrl: hasPhoto ? avatar : parrot,
              size: 168,
              heroTag: profileAvatarHeroTag,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        AppButton(
          label: l10n.profilePhotoChoose,
          leading: AppIcon(
            Assets.icons.galleryLinear,
            size: AppSizes.iconMd,
            color: colors.onBrand,
          ),
          onPressed: removing ? null : onChoose,
        ).entrance(index: 2),
        const SizedBox(height: AppSpacing.md),
        AppButton.secondary(
          label: l10n.profilePhotoTake,
          leading: AppIcon(
            Assets.icons.cameraLinear,
            size: AppSizes.iconMd,
            color: colors.textPrimary,
          ),
          onPressed: removing ? null : onTake,
        ).entrance(index: 3),
        if (hasPhoto) ...[
          const SizedBox(height: AppSpacing.sm),
          AppButton.ghost(
            label: l10n.profilePhotoRemove,
            isLoading: removing,
            onPressed: onRemove,
          ).entrance(index: 4),
        ],
      ],
    );
  }
}

/// A soft brand-tinted halo around the big avatar.
class _PhotoRing extends StatelessWidget {
  const _PhotoRing({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.surface,
        border: Border.all(color: colors.brandMuted, width: 2),
        boxShadow: [
          BoxShadow(
            color: colors.brand.withValues(alpha: 0.16),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Frames the picked photo: drag and pinch it under a circular window,
/// then save exactly what's inside the square as a 512 px picture.
class _Framer extends StatefulWidget {
  const _Framer({
    required this.path,
    required this.saving,
    required this.onChooseAnother,
    super.key,
  });

  final String path;
  final bool saving;
  final VoidCallback onChooseAnother;

  @override
  State<_Framer> createState() => _FramerState();
}

class _FramerState extends State<_Framer> {
  final GlobalKey _boundary = GlobalKey();

  /// Size of the saved photo, in pixels.
  static const double _output = 512;

  Future<void> _use() async {
    final cubit = context.read<ProfilePhotoCubit>();
    final box =
        _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (box == null || !box.hasSize) return;
    final image = await box.toImage(pixelRatio: _output / box.size.width);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null || cubit.isClosed) return;
    await cubit.upload(data.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.lg,
        AppSpacing.gutter,
        AppSpacing.xxl,
      ),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: AppBackButton(
            onPressed: widget.saving
                ? () {}
                : context.read<ProfilePhotoCubit>().cancelFraming,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(l10n.profilePhotoFrameTitle, style: AppTypography.headlineMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.profilePhotoFrameHint,
          style: AppTypography.bodyMedium.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: AppRadii.xxlAll,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final side = constraints.maxWidth;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: colors.surfaceMuted),
                    RepaintBoundary(
                      key: _boundary,
                      child: InteractiveViewer(
                        maxScale: 5,
                        child: Image.file(
                          File(widget.path),
                          width: side,
                          height: side,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                    const IgnorePointer(
                      child: CustomPaint(painter: _CircleWindowPainter()),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: l10n.profilePhotoUse,
          isLoading: widget.saving,
          onPressed: widget.saving ? null : _use,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton.ghost(
          label: l10n.profilePhotoChooseAnother,
          onPressed: widget.saving ? null : widget.onChooseAnother,
        ),
      ],
    );
  }
}

/// Dims everything outside the circle the avatar will show, and rims it.
class _CircleWindowPainter extends CustomPainter {
  const _CircleWindowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final circle = Rect.fromCircle(
      center: rect.center,
      radius: size.shortestSide / 2 - 2,
    );
    canvas
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(rect),
          Path()..addOval(circle),
        ),
        Paint()..color = const Color(0x8C000000),
      )
      ..drawOval(
        circle,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xE6FFFFFF),
      );
  }

  @override
  bool shouldRepaint(_CircleWindowPainter oldDelegate) => false;
}
