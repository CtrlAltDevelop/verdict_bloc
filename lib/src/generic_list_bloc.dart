import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:verdict/verdict.dart';

import 'app_bloc_state.dart';
import 'paged_data.dart';

part 'generic_list_event.dart';
part 'generic_list_state.dart';

/// A paginated, filterable, refreshable list, over items [T] and filter [F].
///
/// Subclasses supply three things and get first load, pull-to-refresh,
/// infinite scroll, filtering and error reporting for free:
///
/// - [fetchPage] — call your API and adapt the response to [PagedData].
/// - [defaultFilter] — the filter used for the first load.
/// - [withPaging] — return a copy of a filter with paging applied.
///
/// ```dart
/// class ItemsBloc extends GenericListBloc<Item, ItemFilter> {
///   ItemsBloc(this._api);
///
///   final ItemApi _api;
///
///   @override
///   ItemFilter get defaultFilter => const ItemFilter();
///
///   @override
///   ItemFilter withPaging(
///     ItemFilter filter, {
///     required int skip,
///     required int take,
///   }) => filter.copyWith(skip: skip, take: take);
///
///   @override
///   Future<Result<PagedData<Item>>> fetchPage(ItemFilter filter) async =>
///       (await _api.list(filter)).map(
///         (page) => PagedData(data: page.items, totalCount: page.total),
///       );
/// }
/// ```
///
/// Out-of-order responses are discarded: every fetch takes a sequence number
/// and a result whose number is stale — because a refresh or a filter change
/// overtook it — is dropped rather than applied over newer data.
///
/// Offset paging drifts when the server's data moves between requests: an item
/// inserted while the user scrolls pushes the next page's first row onto the
/// previous page's last. Override [itemKey] to drop such repeats.
abstract class GenericListBloc<T, F>
    extends Bloc<GenericListEvent<T, F>, AppBlocState<GenericListReady<T, F>>> {
  /// Creates the bloc in an empty ready state.
  GenericListBloc() : super(GenericListReady<T, F>()) {
    on<GenericListInit<T, F>>(_onInit);
    on<GenericListRefreshed<T, F>>(_onRefreshed);
    on<GenericListLoadMore<T, F>>(_onLoadMore);
    on<GenericListFilterApplied<T, F>>(_onFilterApplied);
    on<GenericListItemsUpdated<T, F>>(_onItemsUpdated);
    on<GenericListSearched<T, F>>(_onSearched);
    on<GenericListNearEnd<T, F>>(_onNearEnd);
    on<GenericListOptimisticUpdate<T, F>>(_onOptimisticUpdate);
    on<GenericListCancelled<T, F>>(_onCancelled);
    on<GenericListViewChanged<T, F>>(_onViewChanged);
    on<GenericListSelectionToggled<T, F>>(_onSelectionToggled);
    on<GenericListSelectAll<T, F>>(_onSelectAll);
    on<GenericListSelectionCleared<T, F>>(_onSelectionCleared);
    on<GenericListLoadPrevious<T, F>>(_onLoadPrevious);
  }

  /// How long a search waits for further keystrokes before fetching.
  Duration get searchDebounce => const Duration(milliseconds: 300);

  /// How many items may remain below the viewport before a
  /// [GenericListNearEnd] event loads the next page.
  int get prefetchThreshold => 5;

  /// Returns a copy of [filter] carrying the search [query].
  ///
  /// The default returns [filter] unchanged, so a bloc that never receives a
  /// [GenericListSearched] event needs no override.
  F withQuery(F filter, String query) => filter;

  /// How long a filter's first page stays fresh, or `null` (the default) for
  /// no cache.
  ///
  /// With a ttl, [GenericListFilterApplied] for a filter seen before shows the
  /// cached first page at once. A fresh entry is used as is; a stale one is
  /// shown while a refetch runs ([GenericListReady.isRefreshing]).
  Duration? get cacheTtl => null;

  /// The clock behind [cacheTtl]. Override in tests.
  DateTime now() => DateTime.now();

  // shortcut: unbounded, one entry per filter, evict when filters are many.
  final Map<F, _CacheEntry<T>> _cache = {};

  /// How many times a failed page fetch is retried before the failure is
  /// reported. The default, `0`, never retries.
  int get maxRetries => 0;

  /// The wait before retry number [attempt] (0-based): exponential from
  /// 500 ms, doubling each time. Override for another schedule.
  Duration retryDelay(int attempt) =>
      Duration(milliseconds: 500 * (1 << attempt));

  /// The offset the first load starts at. Override to open a list mid-way and
  /// let [GenericListLoadPrevious] fill in what precedes it. A refresh or a
  /// filter change always restarts from offset 0.
  int get initialSkip => 0;

  Timer? _searchTimer;
  String _query = '';
  bool _refreshing = false;
  bool Function(T item)? _viewWhere;
  int Function(T a, T b)? _viewSortBy;
  Map<Object, T> _selected = const {};

  @override
  Future<void> close() {
    _searchTimer?.cancel();
    return super.close();
  }

  /// How many items to request per page. Override to change it.
  int get pageSize => 20;

  bool _initialized = false;
  List<T>? _items;
  bool _hasMore = false;
  bool _isLoadingMore = false;
  bool _isLoadingPrevious = false;

  /// Offset of the first loaded item.
  int _startSkip = 0;
  F? _activeFilter;
  int? _totalCount;
  int _requestId = 0;

  /// Keys of [_items], built on the first append and then extended a page at a
  /// time, so de-duplicating costs the size of a page rather than the list.
  Set<Object>? _keys;

  /// Rows the server returned that [itemKey] dropped as repeats. The next
  /// page's offset has to step over them, since the server counted them.
  int _droppedDuplicates = 0;

  /// A stable identity for [item], or `null` (the default) to keep every row.
  ///
  /// When set, an appended page drops any item whose key is already loaded.
  /// The offset of the following request still counts the dropped rows, so
  /// paging keeps moving forward instead of re-fetching the same page.
  Object Function(T item)? get itemKey => null;

  /// Fetches one page for [filter], with paging already applied.
  Future<Result<PagedData<T>>> fetchPage(F filter);

  /// The filter used for the first load and for a plain refresh.
  F get defaultFilter;

  /// Returns a copy of [filter] carrying [skip] and [take].
  F withPaging(F filter, {required int skip, required int take});

  GenericListReady<T, F> _buildReady({
    Object? items = _absent,
    bool? hasMore,
    F? activeFilter,
    bool initialLoadFailed = false,
    bool isLoading = false,
    Object? totalCount = _absent,
  }) {
    if (!identical(items, _absent)) {
      _items = items as List<T>?;
      // A replaced list has unknown keys and no dropped rows to step over.
      _keys = null;
      _droppedDuplicates = 0;
    }
    if (hasMore != null) _hasMore = hasMore;
    if (activeFilter != null) _activeFilter = activeFilter;
    if (!identical(totalCount, _absent)) _totalCount = totalCount as int?;

    return GenericListReady<T, F>(
      items: _items,
      hasMore: _hasMore,
      activeFilter: _activeFilter,
      initialLoadFailed: initialLoadFailed,
      isLoading: isLoading,
      isLoadingMore: _isLoadingMore,
      isRefreshing: _refreshing,
      totalCount: _totalCount,
      viewWhere: _viewWhere,
      viewSortBy: _viewSortBy,
      selectedItems: _selected.values.toList(growable: false),
      hasPrevious: _items != null && _startSkip > 0,
      isLoadingPrevious: _isLoadingPrevious,
    );
  }

  /// Whether another page exists after one totalling [loadedCount] items,
  /// whose last response carried [pageLength] items and reported [totalCount].
  ///
  /// The server's total wins when it reports one, so a final page that happens
  /// to come back exactly full does not cost an extra empty round trip. With
  /// no total, a short page is the only signal that the end was reached.
  bool _hasMoreAfter({
    required int loadedCount,
    required int pageLength,
    required int? totalCount,
  }) {
    // An empty page ends the list whatever the total claims — trusting the
    // total here would retry the same empty page forever.
    if (pageLength == 0) return false;
    if (totalCount != null) return loadedCount < totalCount;
    return pageLength >= pageSize;
  }

  /// Reports [failure], then settles back on [settled].
  ///
  /// The message carries [settled] as its snapshot so the UI keeps rendering
  /// while the error is shown.
  void _emitFailure(
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
    Failure failure,
    GenericListReady<T, F> settled,
  ) {
    emit(
      AppBlocMessage<GenericListReady<T, F>>(
        previous: settled,
        type: MessageType.error,
        failure: failure,
      ),
    );
    emit(settled);
  }

  Future<void> _onInit(
    GenericListInit<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) async {
    if (_initialized) return;
    _initialized = true;
    emit(_buildReady(items: null, isLoading: true));
    await _fetch(emit, defaultFilter, skip: initialSkip);
  }

  Future<void> _onRefreshed(
    GenericListRefreshed<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) async {
    // A refresh already running will deliver the same data.
    if (_refreshing) return;
    final filter = _activeFilter ?? defaultFilter;
    _isLoadingMore = false;
    _isLoadingPrevious = false;
    _refreshing = true;
    emit(_buildReady(isLoading: true));
    await _fetch(emit, filter, skip: 0, activeFilter: filter);
  }

  Future<void> _onFilterApplied(
    GenericListFilterApplied<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) async {
    _selected = const {};
    if (event.prefetchedItems != null) {
      // Adopt the caller's results, and bump the sequence so any fetch still
      // in flight cannot land on top of them.
      _requestId++;
      _startSkip = 0;
      _isLoadingMore = false;
      _isLoadingPrevious = false;
      _refreshing = false;
      emit(
        _buildReady(
          items: event.prefetchedItems,
          hasMore: event.prefetchedHasMore,
          activeFilter: event.filter,
          totalCount: event.prefetchedTotalCount,
        ),
      );
      return;
    }

    _isLoadingMore = false;
    _isLoadingPrevious = false;
    _refreshing = false;
    final ttl = cacheTtl;
    final cached = ttl == null ? null : _cache[event.filter];
    if (cached != null) {
      _requestId++;
      final stale = now().difference(cached.storedAt) >= ttl!;
      _refreshing = stale;
      emit(
        _buildReady(
          items: cached.items,
          hasMore: cached.hasMore,
          activeFilter: event.filter,
          totalCount: cached.totalCount,
          isLoading: stale,
        ),
      );
      if (stale) {
        await _fetch(emit, event.filter, skip: 0, activeFilter: event.filter);
      }
      return;
    }
    emit(_buildReady(items: null, isLoading: true));
    await _fetch(emit, event.filter, skip: 0, activeFilter: event.filter);
  }

  Future<void> _onLoadMore(
    GenericListLoadMore<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) async {
    final loaded = _items;
    if (loaded == null ||
        !_hasMore ||
        _isLoadingMore ||
        _isLoadingPrevious ||
        _refreshing) {
      return;
    }

    _isLoadingMore = true;
    // Emit before awaiting so the footer spinner is visible for the whole
    // fetch, not just after it lands.
    emit(_buildReady());
    final requestId = ++_requestId;
    final result = await _fetchWithRetry(
      withPaging(
        _activeFilter ?? defaultFilter,
        skip: _startSkip + loaded.length + _droppedDuplicates,
        take: pageSize,
      ),
      requestId,
    );
    if (isClosed || requestId != _requestId) return;
    _isLoadingMore = false;

    switch (result) {
      case Ok(:final value):
        final page = value.data ?? const [];
        final dropped = _droppedDuplicates;
        final (fresh, keys) = _withoutRepeats(loaded, page);
        // Keep the total the first page reported when a later page omits it —
        // plenty of APIs send the count only on the first response.
        final total = value.totalCount ?? _totalCount;
        final rowsFetched = _startSkip + loaded.length + dropped + page.length;
        emit(
          _buildReady(
            // Nothing new to add: keep the list itself, which skips an O(n)
            // copy and lets state equality short-circuit on identity.
            items: fresh.isEmpty ? loaded : [...loaded, ...fresh],
            hasMore: _hasMoreAfter(
              loadedCount: rowsFetched,
              pageLength: page.length,
              totalCount: total,
            ),
            totalCount: total,
          ),
        );
        // _buildReady forgets the keys along with the list it replaced; this
        // list is the old one plus [fresh], so the extended set still holds.
        _keys = keys;
        _droppedDuplicates = dropped + (page.length - fresh.length);
      case Err(:final failure):
        _emitFailure(emit, failure, _buildReady());
    }
  }

  Future<void> _onLoadPrevious(
    GenericListLoadPrevious<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) async {
    final loaded = _items;
    if (loaded == null ||
        _startSkip == 0 ||
        _isLoadingMore ||
        _isLoadingPrevious ||
        _refreshing) {
      return;
    }

    _isLoadingPrevious = true;
    emit(_buildReady());
    final requestId = ++_requestId;
    final skip = _startSkip > pageSize ? _startSkip - pageSize : 0;
    final result = await _fetchWithRetry(
      withPaging(
        _activeFilter ?? defaultFilter,
        skip: skip,
        take: _startSkip - skip,
      ),
      requestId,
    );
    if (isClosed || requestId != _requestId) return;
    _isLoadingPrevious = false;

    switch (result) {
      case Ok(:final value):
        final (fresh, keys) = _withoutRepeats(loaded, value.data ?? const []);
        _startSkip = skip;
        emit(
          _buildReady(
            items: fresh.isEmpty ? loaded : [...fresh, ...loaded],
            totalCount: value.totalCount ?? _totalCount,
          ),
        );
        _keys = keys;
      case Err(:final failure):
        _emitFailure(emit, failure, _buildReady());
    }
  }

  void _onItemsUpdated(
    GenericListItemsUpdated<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    final loaded = _items;
    if (loaded == null) return;
    final updated = event.updater(loaded);
    // Nothing changed: skip the emit and the deep list comparison it costs.
    if (identical(updated, loaded)) return;
    emit(_buildReady(items: updated));
  }

  void _onSearched(
    GenericListSearched<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    _searchTimer?.cancel();
    if (event.query == _query) return;
    _searchTimer = Timer(searchDebounce, () {
      if (isClosed) return;
      _query = event.query;
      add(
        GenericListFilterApplied<T, F>(
          withQuery(_activeFilter ?? defaultFilter, event.query),
        ),
      );
    });
  }

  Future<void> _onNearEnd(
    GenericListNearEnd<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) async {
    if (event.remaining > prefetchThreshold) return;
    await _onLoadMore(GenericListLoadMore<T, F>(), emit);
  }

  Future<void> _onOptimisticUpdate(
    GenericListOptimisticUpdate<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) async {
    final before = _items;
    if (before == null) return;
    final applied = event.apply(before);
    emit(_buildReady(items: applied));

    final result = await event.commit();
    if (isClosed) return;
    if (result case Err(:final failure)) {
      // Only roll back if nothing else rewrote the list in the meantime.
      final settled = identical(_items, applied)
          ? _buildReady(items: before)
          : _buildReady();
      _emitFailure(emit, failure, settled);
    }
  }

  void _onViewChanged(
    GenericListViewChanged<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    _viewWhere = event.where;
    _viewSortBy = event.sortBy;
    emit(_buildReady());
  }

  Object _selectionKey(T item) => itemKey?.call(item) ?? item as Object;

  void _onSelectionToggled(
    GenericListSelectionToggled<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    final key = _selectionKey(event.item);
    _selected = _selected.containsKey(key)
        ? {
            for (final entry in _selected.entries)
              if (entry.key != key) entry.key: entry.value,
          }
        : {..._selected, key: event.item};
    emit(_buildReady());
  }

  void _onSelectAll(
    GenericListSelectAll<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    final visible = _buildReady().visibleItems ?? const [];
    _selected = {for (final item in visible) _selectionKey(item): item};
    emit(_buildReady());
  }

  void _onSelectionCleared(
    GenericListSelectionCleared<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    _selected = const {};
    emit(_buildReady());
  }

  void _onCancelled(
    GenericListCancelled<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    // Bumping the sequence makes any fetch in flight land as stale.
    _requestId++;
    _isLoadingMore = false;
    _isLoadingPrevious = false;
    _refreshing = false;
    emit(_buildReady(initialLoadFailed: false));
  }

  /// [fetchPage], retried up to [maxRetries] times with [retryDelay] between
  /// tries. Gives up early once [requestId] is no longer the current request.
  Future<Result<PagedData<T>>> _fetchWithRetry(F filter, int requestId) async {
    var attempt = 0;
    while (true) {
      final result = await fetchPage(filter);
      if (result is Ok || attempt >= maxRetries) return result;
      await Future<void>.delayed(retryDelay(attempt++));
      if (isClosed || requestId != _requestId) return result;
    }
  }

  /// [page] without the items whose [itemKey] is already in [loaded], plus the
  /// key set covering [loaded] and the items kept.
  (List<T>, Set<Object>?) _withoutRepeats(List<T> loaded, List<T> page) {
    final keyOf = itemKey;
    if (keyOf == null) return (page, null);

    final keys = _keys ?? {for (final item in loaded) keyOf(item)};
    final fresh = <T>[];
    for (final item in page) {
      if (keys.add(keyOf(item))) fresh.add(item);
    }
    return (fresh, keys);
  }

  Future<void> _fetch(
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
    F filter, {
    required int skip,
    F? activeFilter,
  }) async {
    final requestId = ++_requestId;
    final result = await _fetchWithRetry(
      withPaging(filter, skip: skip, take: pageSize),
      requestId,
    );
    if (isClosed || requestId != _requestId) return;
    _refreshing = false;

    switch (result) {
      case Ok(:final value):
        final page = value.data ?? const [];
        final hasMore = _hasMoreAfter(
          loadedCount: skip + page.length,
          pageLength: page.length,
          totalCount: value.totalCount,
        );
        _startSkip = skip;
        if (cacheTtl != null) {
          _cache[filter] = _CacheEntry(page, hasMore, value.totalCount, now());
        }
        emit(
          _buildReady(
            items: page,
            hasMore: hasMore,
            activeFilter: activeFilter,
            totalCount: value.totalCount,
          ),
        );
      case Err(:final failure):
        // A failed first load leaves nothing to show, so the UI needs to
        // offer a retry rather than an empty state.
        _emitFailure(
          emit,
          failure,
          _buildReady(initialLoadFailed: _items == null),
        );
    }
  }
}

/// A cached first page.
class _CacheEntry<T> {
  const _CacheEntry(this.items, this.hasMore, this.totalCount, this.storedAt);

  final List<T> items;
  final bool hasMore;
  final int? totalCount;
  final DateTime storedAt;
}
