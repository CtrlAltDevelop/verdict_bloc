part of 'generic_list_bloc.dart';

const Object _absent = Object();

/// [GenericListReady.visibleItems], computed once per state.
final Expando<List<Object?>> _visibleItems = Expando();

/// The ready state of a [GenericListBloc].
///
/// [items] distinguishes three situations that a plain empty list cannot:
///
/// - `null` with [initialLoadFailed] `false` — still loading, nothing yet.
/// - `null` with [initialLoadFailed] `true` — the first load failed; show a
///   retry rather than an empty state.
/// - `[]` — loaded successfully and there is genuinely nothing to show.
final class GenericListReady<T, F>
    extends AppBlocState<GenericListReady<T, F>> {
  /// Creates a ready state.
  const GenericListReady({
    this.items,
    this.hasMore = false,
    this.activeFilter,
    this.initialLoadFailed = false,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.isRefreshing = false,
    this.totalCount,
    this.viewWhere,
    this.viewSortBy,
    this.selectedItems = const [],
    this.hasPrevious = false,
    this.isLoadingPrevious = false,
    this.loadMoreFailure,
    this.loadFailure,
  });

  /// The items loaded so far, across every page fetched.
  final List<T>? items;

  /// Whether another page can still be fetched.
  ///
  /// When the server reports a [totalCount] that total decides; otherwise a
  /// full last page is taken to imply more. This says a page *exists*, not
  /// that one is being fetched — for a footer spinner use [isLoadingMore].
  final bool hasMore;

  /// The filter that produced [items].
  final F? activeFilter;

  /// Whether the first load failed, leaving [items] `null`.
  final bool initialLoadFailed;

  /// Whether a first page or a refresh is in flight.
  ///
  /// Appending a page sets [isLoadingMore] instead, so [items] stays rendered
  /// and the list shows its own footer spinner rather than a full-screen one.
  final bool isLoading;

  /// Whether another page is being appended right now.
  ///
  /// Drive the list's footer spinner from this rather than from [hasMore]:
  /// [hasMore] only says another page *exists*, so a footer keyed to it spins
  /// forever between fetches and keeps spinning after an append fails.
  final bool isLoadingMore;

  /// Whether a refresh is in flight. [items] stays loaded meanwhile, so show a
  /// pull-to-refresh indicator, not a blank loading screen. [isLoading] is
  /// also `true` during a refresh.
  final bool isRefreshing;

  /// Server-reported total for [activeFilter], from the load that produced
  /// [items].
  ///
  /// Lets a filter sheet show a result count without a fetch of its own.
  final int? totalCount;

  /// Local predicate set by [GenericListViewChanged], or `null`.
  final bool Function(T item)? viewWhere;

  /// Local ordering set by [GenericListViewChanged], or `null`.
  final int Function(T a, T b)? viewSortBy;

  /// Whether an earlier page exists before [items]. Only a bloc that starts
  /// past the beginning ([GenericListBloc.initialSkip]) has one.
  final bool hasPrevious;

  /// Whether the previous page is being prepended right now.
  final bool isLoadingPrevious;

  /// Why the last append failed, or `null`. Show a retry footer for it that
  /// dispatches [GenericListLoadMoreRetried]; it clears once the append is
  /// tried again or the list is reloaded.
  final Failure? loadMoreFailure;

  /// Why the last first load, filter change or refresh failed, or `null`. It
  /// clears when another load starts or one succeeds. A failed append is in
  /// [loadMoreFailure] instead.
  final Failure? loadFailure;

  /// Items picked with [GenericListSelectionToggled] or
  /// [GenericListSelectAll], in the order they were picked.
  final List<T> selectedItems;

  /// Whether anything is selected.
  bool get isSelecting => selectedItems.isNotEmpty;

  /// [items] with the local view applied: filtered by [viewWhere], then
  /// ordered by [viewSortBy]. Equal to [items] when no view is set.
  ///
  /// With a view set, the result is computed on first access and is
  /// unmodifiable.
  List<T>? get visibleItems {
    final all = items;
    if (all == null || (viewWhere == null && viewSortBy == null)) return all;
    final cached = _visibleItems[this];
    if (cached != null) return cached as List<T>;
    final kept = viewWhere == null ? [...all] : all.where(viewWhere!).toList();
    if (viewSortBy != null) kept.sort(viewSortBy);
    final visible = List<T>.unmodifiable(kept);
    _visibleItems[this] = visible;
    return visible;
  }

  /// [visibleItems] grouped by [keyOf], or `null` while there are none to
  /// group. Sections come in the order their keys first appear, and items keep
  /// their order within one.
  List<GenericListSection<K, T>>? sectionsBy<K>(K Function(T item) keyOf) {
    final visible = visibleItems;
    if (visible == null) return null;
    final groups = <K, List<T>>{};
    for (final item in visible) {
      groups.putIfAbsent(keyOf(item), () => []).add(item);
    }
    return [
      for (final MapEntry(:key, :value) in groups.entries)
        GenericListSection(key: key, items: value),
    ];
  }

  @override
  GenericListReady<T, F> get ready => this;

  @override
  List<Object?> get props => [
    items,
    hasMore,
    activeFilter,
    initialLoadFailed,
    isLoading,
    isLoadingMore,
    isRefreshing,
    totalCount,
    viewWhere,
    viewSortBy,
    selectedItems,
    hasPrevious,
    isLoadingPrevious,
    loadMoreFailure,
    loadFailure,
  ];
}
