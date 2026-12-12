import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/app/router/app_routes.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/extensions/context_x.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/features/catalog/domain/entities/restaurant.dart';
import 'package:tavada_eats/features/catalog/domain/entities/review.dart';
import 'package:tavada_eats/features/restaurant/presentation/bloc/review_composer_cubit.dart';
import 'package:tavada_eats/gen/assets.gen.dart';
import 'package:tavada_eats/shared/widgets/widgets.dart';

/// Opens the review composer for [restaurantId] — a new review starting at
/// [initialRating] stars, or the customer's [existing] one to edit/delete.
///
/// Reviews belong to an account: guests are offered to sign in instead
/// (and come back here afterwards). Resolves to what happened, `null` when
/// nothing changed; a toast confirms it.
///
/// Only one composer (or sign-in prompt) is open at a time: sliding a
/// finger across the stars would otherwise open one per star.
Future<ReviewOutcome?> openReviewComposer(
  BuildContext context, {
  required String restaurantId,
  int initialRating = 0,
  Review? existing,
}) async {
  if (_composerOpen) return null;
  _composerOpen = true;
  try {
    return await _openReviewComposer(
      context,
      restaurantId: restaurantId,
      initialRating: initialRating,
      existing: existing,
    );
  } finally {
    _composerOpen = false;
  }
}

bool _composerOpen = false;

Future<ReviewOutcome?> _openReviewComposer(
  BuildContext context, {
  required String restaurantId,
  required int initialRating,
  required Review? existing,
}) async {
  final l10n = context.l10n;
  if (context.read<SessionCubit>().state.isGuest) {
    final here = GoRouterState.of(context).uri;
    final signIn = await showConfirmDialog(
      context: context,
      title: l10n.reviewsSignInTitle,
      message: l10n.reviewsSignInMessage,
      confirmLabel: l10n.signInRequiredAction,
    );
    if (signIn && context.mounted) {
      unawaited(context.push(AppRoutes.withReturnTo(AppRoutes.login, here)));
    }
    return null;
  }
  // Owned here, not by the sheet: a save still running when the sheet is
  // swiped away lands anyway, and the caller must still hear about it.
  final cubit = ReviewComposerCubit(
    sl(),
    restaurantId,
    existing: existing,
    initialRating: initialRating,
  );
  final popped = await showAppBottomSheet<ReviewOutcome>(
    context: context,
    title: existing == null ? l10n.reviewsComposerTitle : l10n.reviewsEditMine,
    builder: (_) => BlocProvider.value(value: cubit, child: const _Composer()),
  );
  if (cubit.state.status.isSubmitting) {
    await cubit.stream.firstWhere((s) => !s.status.isSubmitting);
  }
  final outcome = popped ?? cubit.state.outcome;
  await cubit.close();
  if (outcome != null && context.mounted) {
    Haptics.success();
    AppToast.show(
      context,
      switch (outcome) {
        ReviewOutcome.posted => l10n.reviewsPosted,
        ReviewOutcome.updated => l10n.reviewsUpdated,
        ReviewOutcome.deleted => l10n.reviewsDeleted,
      },
      type: ToastType.success,
    );
  }
  return outcome;
}

/// "Terrible" … "Excellent!" for 1–5 stars.
String reviewRatingLabel(AppLocalizations l10n, int stars) => switch (stars) {
  1 => l10n.reviewsRating1,
  2 => l10n.reviewsRating2,
  3 => l10n.reviewsRating3,
  4 => l10n.reviewsRating4,
  _ => l10n.reviewsRating5,
};

class _Composer extends StatelessWidget {
  const _Composer();

  Future<void> _confirmDelete(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<ReviewComposerCubit>();
    final ok = await showConfirmDialog(
      context: context,
      title: l10n.reviewsDeleteTitle,
      message: l10n.reviewsDeleteMessage,
      confirmLabel: l10n.reviewsDelete,
      isDestructive: true,
    );
    if (ok) await cubit.delete();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final cubit = context.read<ReviewComposerCubit>();
    return BlocConsumer<ReviewComposerCubit, ReviewComposerState>(
      listenWhen: (a, b) => a.outcome != b.outcome && b.outcome != null,
      listener: (context, state) => Navigator.of(context).pop(state.outcome),
      builder: (context, state) {
        final busy = state.status.isSubmitting;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.lg,
            AppSpacing.gutter,
            MediaQuery.paddingOf(context).bottom + AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: StarPicker(
                  rating: state.rating,
                  size: 40,
                  onChanged: busy ? null : cubit.rate,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              AnimatedSwitcher(
                duration: AppDurations.fast,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.9, end: 1).animate(animation),
                    child: child,
                  ),
                ),
                child: Text(
                  state.rating == 0
                      ? l10n.reviewsPickRating
                      : reviewRatingLabel(l10n, state.rating),
                  key: ValueKey(state.rating),
                  textAlign: TextAlign.center,
                  style: AppTypography.labelLarge.copyWith(
                    color: state.rating == 0
                        ? colors.textSecondary
                        : colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                initialValue: state.comment,
                hint: l10n.reviewsComposerHint,
                minLines: 3,
                maxLines: 5,
                maxLength: ReviewComposerCubit.maxCommentLength,
                enabled: !busy,
                textCapitalization: TextCapitalization.sentences,
                onChanged: cubit.write,
              ),
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '${state.comment.length}/'
                  '${ReviewComposerCubit.maxCommentLength}',
                  style: AppTypography.caption.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ),
              if (state.failure != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  state.failure!.localizedMessage(l10n),
                  style: AppTypography.bodySmall.copyWith(color: colors.error),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: cubit.isEditing ? l10n.reviewsUpdate : l10n.reviewsPost,
                isLoading: busy,
                onPressed: state.canSubmit ? cubit.submit : null,
              ),
              if (cubit.isEditing) ...[
                const SizedBox(height: AppSpacing.sm),
                AppButton(
                  label: l10n.reviewsDelete,
                  variant: AppButtonVariant.ghost,
                  onPressed: busy ? null : () => _confirmDelete(context),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Five big stars to pick a rating: tap one, or slide a finger across.
/// Each newly lit star pops in turn.
class StarPicker extends StatelessWidget {
  const StarPicker({
    required this.rating,
    required this.onChanged,
    super.key,
    this.size = 32,
    this.spacing = 8,
  });

  final int rating;
  final ValueChanged<int>? onChanged;
  final double size;
  final double spacing;

  void _pick(Offset local) {
    final stars = (local.dx / (size + spacing)).floor() + 1;
    final next = stars.clamp(1, 5);
    if (next != rating) {
      Haptics.selection();
      onChanged?.call(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = context.l10n;
    return Semantics(
      slider: true,
      label: l10n.reviewsPickRating,
      // Screen readers need the value either side of an adjustable one.
      value: rating == 0 ? '0/5' : reviewRatingLabel(l10n, rating),
      increasedValue: rating >= 5 ? '' : reviewRatingLabel(l10n, rating + 1),
      decreasedValue: rating <= 1 ? '' : reviewRatingLabel(l10n, rating - 1),
      onIncrease: onChanged == null || rating >= 5
          ? null
          : () => onChanged!(rating + 1),
      onDecrease: onChanged == null || rating <= 1
          ? null
          : () => onChanged!(rating - 1),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: onChanged == null ? null : (d) => _pick(d.localPosition),
        onHorizontalDragUpdate: onChanged == null
            ? null
            : (d) => _pick(d.localPosition),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 5; i++)
              Padding(
                padding: EdgeInsets.only(right: i == 4 ? 0 : spacing),
                child: _Star(
                  lit: i < rating,
                  size: size,
                  // Stagger the pops so a 5 ripples left to right.
                  delay: Duration(milliseconds: 45 * i),
                  litColor: colors.rating,
                  idleColor: colors.border,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Star extends StatelessWidget {
  const _Star({
    required this.lit,
    required this.size,
    required this.delay,
    required this.litColor,
    required this.idleColor,
  });

  final bool lit;
  final double size;
  final Duration delay;
  final Color litColor;
  final Color idleColor;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final icon = AppIcon(
      Assets.icons.starBold,
      size: size,
      color: lit ? litColor : idleColor,
    );
    if (still || !lit) return icon;
    // Keyed on `lit`, so the pop replays each time the star lights up.
    return TweenAnimationBuilder<double>(
      key: const ValueKey('lit'),
      tween: Tween(begin: 0, end: 1),
      duration: AppDurations.slow + delay,
      curve: Interval(
        delay.inMilliseconds / (AppDurations.slow + delay).inMilliseconds,
        1,
        curve: Curves.elasticOut,
      ),
      builder: (context, t, child) => Transform.scale(
        scale: 0.6 + 0.4 * t,
        child: Transform.rotate(angle: (1 - t) * -0.4, child: child),
      ),
      child: icon,
    );
  }
}

/// Restaurant page: "How was Mide Lagos?" with stars to start a review, or
/// the customer's own review with an edit action. [onChanged] runs after a
/// review was posted, edited or deleted.
class RateRestaurantCard extends StatelessWidget {
  const RateRestaurantCard({
    required this.restaurant,
    required this.onChanged,
    super.key,
  });

  final Restaurant restaurant;
  final VoidCallback onChanged;

  Future<void> _open(
    BuildContext context, {
    int initialRating = 0,
    Review? existing,
  }) async {
    final outcome = await openReviewComposer(
      context,
      restaurantId: restaurant.id,
      initialRating: initialRating,
      existing: existing,
    );
    if (outcome != null) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final mine = restaurant.myReview;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: AppRadii.xlAll,
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: AppShadows.ink.withValues(
              alpha: context.isDark ? 0.4 : 0.06,
            ),
            offset: const Offset(0, 8),
            blurRadius: 20,
            spreadRadius: -8,
          ),
        ],
      ),
      child: AnimatedSize(
        duration: AppDurations.normal,
        curve: AppCurves.emphasized,
        alignment: Alignment.topCenter,
        child: mine == null
            ? Column(
                key: const ValueKey('ask'),
                children: [
                  Text(
                    l10n.reviewsRatePrompt(restaurant.name),
                    textAlign: TextAlign.center,
                    style: AppTypography.labelLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l10n.reviewsRateHint,
                    textAlign: TextAlign.center,
                    style: AppTypography.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  StarPicker(
                    rating: 0,
                    onChanged: (stars) =>
                        unawaited(_open(context, initialRating: stars)),
                  ),
                ],
              )
            : Column(
                key: const ValueKey('mine'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppAvatar(
                        imageUrl:
                            context.select<SessionCubit, String?>(
                              (c) => c.state.user?.avatarUrl,
                            ) ??
                            mine.avatarUrl ??
                            Assets.images.avatars.parrot.path,
                        size: AppSizes.avatarSm,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(l10n.reviewsYours, style: AppTypography.labelLarge),
                      const Spacer(),
                      AppLinkButton(
                        label: l10n.commonEdit,
                        color: colors.brand,
                        style: AppTypography.labelMedium,
                        onPressed: () => _open(context, existing: mine),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      RatingStars(rating: mine.rating.toDouble(), size: 18),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        reviewRatingLabel(l10n, mine.rating),
                        style: AppTypography.labelMedium.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  if (mine.comment.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      mine.comment,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
