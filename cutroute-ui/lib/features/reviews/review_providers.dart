import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/consent_store.dart';
import '../../core/utils/date_formatting.dart';
import 'review_logic.dart';
import 'review_models.dart';
import 'review_repository.dart';

typedef ReviewsClock = DateTime Function();

/// Clock provider for local day calculations; tests override this to step past
/// midnight or check today/yesterday labels.
final reviewsClockProvider = Provider<ReviewsClock>((ref) => DateTime.now);

final reviewConsentStoreProvider = Provider<ConsentStore>((ref) {
  return SecureConsentStore(
    storageKey: 'ai_review_gemini_notice_accepted',
    logLabel: 'review consent',
  );
});

const Object _sentinel = Object();

class ReviewsState {
  final DateTime today;
  final List<Review>? reviews;
  final bool isLoading;
  final bool isRefreshing;
  final Object? loadError;
  final Object? refreshError;
  final ReviewType? generatingType;
  final Set<String> redoingIds;
  final ReviewActionFailure? actionFailure;
  final ReviewType? lastFailedType;

  const ReviewsState({
    required this.today,
    this.reviews,
    this.isLoading = false,
    this.isRefreshing = false,
    this.loadError,
    this.refreshError,
    this.generatingType,
    this.redoingIds = const {},
    this.actionFailure,
    this.lastFailedType,
  });

  Review? findForToday(ReviewType type) {
    final list = reviews;
    if (list == null) return null;
    final wireToday = formatWireDate(today);
    for (final r in list) {
      if (r.reviewType == type && r.date == wireToday) {
        return r;
      }
    }
    return null;
  }

  Review? findById(String id) {
    final list = reviews;
    if (list == null) return null;
    for (final r in list) {
      if (r.id == id) return r;
    }
    return null;
  }

  ReviewsState copyWith({
    DateTime? today,
    List<Review>? reviews,
    bool? isLoading,
    bool? isRefreshing,
    Object? loadError = _sentinel,
    Object? refreshError = _sentinel,
    Object? generatingType = _sentinel,
    Set<String>? redoingIds,
    Object? actionFailure = _sentinel,
    Object? lastFailedType = _sentinel,
  }) {
    return ReviewsState(
      today: today ?? this.today,
      reviews: reviews ?? this.reviews,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      loadError: identical(loadError, _sentinel) ? this.loadError : loadError,
      refreshError: identical(refreshError, _sentinel)
          ? this.refreshError
          : refreshError,
      generatingType: identical(generatingType, _sentinel)
          ? this.generatingType
          : generatingType as ReviewType?,
      redoingIds: redoingIds ?? this.redoingIds,
      actionFailure: identical(actionFailure, _sentinel)
          ? this.actionFailure
          : actionFailure as ReviewActionFailure?,
      lastFailedType: identical(lastFailedType, _sentinel)
          ? this.lastFailedType
          : lastFailedType as ReviewType?,
    );
  }
}

class ReviewsController extends Notifier<ReviewsState> {
  int _loadSeq = 0;
  int _inFlightLoads = 0;
  bool _pendingInitialLoad = false;
  bool _active = false;
  int _buildGen = 0;

  bool get _isMounted => ref.mounted && _active;

  @override
  ReviewsState build() {
    final gen = ++_buildGen;
    _active = true;
    ref.onDispose(() {
      if (_buildGen == gen) {
        _active = false;
      }
    });
    _loadSeq = 0;
    _inFlightLoads = 0;
    final today = stripTime(ref.read(reviewsClockProvider)());
    _pendingInitialLoad = true;
    Future.microtask(() {
      if (!_isMounted || _buildGen != gen) return;
      if (_pendingInitialLoad) {
        _pendingInitialLoad = false;
        loadReviews();
      }
    });
    return ReviewsState(today: today, isLoading: true);
  }

  void clearActionFailure() {
    if (!_isMounted) return;
    if (state.actionFailure != null || state.lastFailedType != null) {
      state = state.copyWith(actionFailure: null, lastFailedType: null);
    }
  }

  Future<void> onTabEntered() async {
    if (!_isMounted) return;
    clearActionFailure();
    final nowToday = stripTime(ref.read(reviewsClockProvider)());
    if (_pendingInitialLoad) {
      if (nowToday == state.today) {
        return;
      }
      _pendingInitialLoad = false;
      return loadReviews(todayOverride: nowToday);
    }
    if (nowToday != state.today) {
      return loadReviews(todayOverride: nowToday);
    }
    return loadReviews(keepExisting: state.reviews != null);
  }

  Future<void> syncClockIfNeeded() async {
    if (!_isMounted) return;
    final nowToday = stripTime(ref.read(reviewsClockProvider)());
    if (nowToday == state.today) return;
    _pendingInitialLoad = false;
    await loadReviews(todayOverride: nowToday);
  }

  Future<void> refresh() {
    if (!_isMounted) return Future<void>.value();
    return loadReviews(keepExisting: state.reviews != null);
  }

  Future<void> loadReviews({
    DateTime? todayOverride,
    bool keepExisting = false,
  }) async {
    if (!_isMounted) return;
    final callGen = _buildGen;
    _pendingInitialLoad = false;
    final targetToday =
        todayOverride ?? stripTime(ref.read(reviewsClockProvider)());
    if (targetToday != state.today) {
      state = ReviewsState(
        today: targetToday,
        isLoading: true,
        generatingType: state.generatingType,
        redoingIds: state.redoingIds,
      );
      keepExisting = false;
    }

    final seq = ++_loadSeq;
    _inFlightLoads++;
    final repo = ref.read(reviewRepositoryProvider);
    final canKeep =
        keepExisting && state.today == targetToday && state.reviews != null;

    state = state.copyWith(
      isLoading: !canKeep,
      isRefreshing: canKeep,
      loadError: null,
      refreshError: null,
    );

    try {
      final result = await repo.list(days: 7);
      if (!_isMounted ||
          _buildGen != callGen ||
          seq != _loadSeq ||
          state.today != targetToday) {
        return;
      }
      state = state.copyWith(
        reviews: result,
        isLoading: false,
        isRefreshing: false,
        loadError: null,
        refreshError: null,
      );
    } catch (e) {
      debugPrint('Failed to load reviews: ${e.runtimeType}');
      if (!_isMounted ||
          _buildGen != callGen ||
          seq != _loadSeq ||
          state.today != targetToday) {
        return;
      }
      if (canKeep) {
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
          refreshError: e,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
          loadError: e,
        );
      }
    } finally {
      if (_isMounted && _buildGen == callGen && _inFlightLoads > 0) {
        _inFlightLoads--;
      }
    }
  }

  Future<Review?> createReview(ReviewType type) async {
    if (!_isMounted || state.generatingType != null) return null;
    final callGen = _buildGen;
    final repo = ref.read(reviewRepositoryProvider);
    final targetDate = formatWireDate(state.today);

    state = state.copyWith(
      generatingType: type,
      actionFailure: null,
      lastFailedType: null,
    );

    try {
      final created = await repo.create(
        type: type,
        date: targetDate,
        redo: false,
      );
      if (!_isMounted || _buildGen != callGen) {
        return null;
      }
      final wasListNull = state.reviews == null;
      final hadInFlightLoad = _inFlightLoads > 0;
      final updatedList = upsertReviewInList(
        state.reviews ?? const [],
        created,
      );
      state = state.copyWith(
        reviews: updatedList,
        isLoading: false,
        generatingType: null,
        loadError: null,
        refreshError: null,
        actionFailure: null,
        lastFailedType: null,
      );
      if (hadInFlightLoad || wasListNull) {
        unawaited(loadReviews(keepExisting: true));
      }
      return created;
    } catch (e) {
      debugPrint('Failed to create review: ${e.runtimeType}');
      if (!_isMounted || _buildGen != callGen) {
        return null;
      }
      final failure = classifyReviewActionError(e);
      state = state.copyWith(
        generatingType: null,
        actionFailure: failure,
        lastFailedType: type,
      );
      if (failure.shouldReloadList) {
        unawaited(loadReviews(keepExisting: state.reviews != null));
      }
      return null;
    }
  }

  Future<({Review? review, ReviewActionFailure? failure})> redoReview(
    Review review,
  ) async {
    if (!_isMounted || state.redoingIds.contains(review.id)) {
      return (review: null, failure: null);
    }
    final callGen = _buildGen;
    final repo = ref.read(reviewRepositoryProvider);

    state = state.copyWith(redoingIds: {...state.redoingIds, review.id});

    try {
      final updated = await repo.create(
        type: review.reviewType,
        date: review.date,
        redo: true,
      );
      if (!_isMounted || _buildGen != callGen) {
        return (review: null, failure: null);
      }
      final wasListNull = state.reviews == null;
      final hadInFlightLoad = _inFlightLoads > 0;
      final nextRedoing = Set<String>.from(state.redoingIds)..remove(review.id);
      final updatedList = upsertReviewInList(
        state.reviews ?? const [],
        updated,
      );
      state = state.copyWith(
        reviews: updatedList,
        isLoading: false,
        redoingIds: nextRedoing,
        loadError: null,
        refreshError: null,
      );
      if (hadInFlightLoad || wasListNull) {
        unawaited(loadReviews(keepExisting: true));
      }
      return (review: updated, failure: null);
    } catch (e) {
      debugPrint('Failed to redo review: ${e.runtimeType}');
      if (!_isMounted || _buildGen != callGen) {
        return (review: null, failure: null);
      }
      final nextRedoing = Set<String>.from(state.redoingIds)..remove(review.id);
      state = state.copyWith(redoingIds: nextRedoing);
      final failure = classifyReviewActionError(e);
      if (failure.shouldReloadList) {
        unawaited(loadReviews(keepExisting: state.reviews != null));
      }
      return (review: null, failure: failure);
    }
  }
}

final reviewsControllerProvider =
    NotifierProvider<ReviewsController, ReviewsState>(ReviewsController.new);
