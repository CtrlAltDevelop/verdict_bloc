part of 'generic_list_bloc.dart';

/// Polling, seeding and refresh-all, apart to keep the bloc's file readable.
extension _ExtraHandlers<T, F> on GenericListBloc<T, F> {
  void _onPollingStarted(
    GenericListPollingStarted<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    _pollTimer?.cancel();
    // A zero interval would starve the event loop.
    if (event.interval <= Duration.zero) return;
    _pollTimer = Timer.periodic(event.interval, (_) => _poll());
  }

  void _onPollingStopped(
    GenericListPollingStopped<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// One polling tick. Skipped while anything is in flight, so that a slow
  /// server is not piled on and an unconfirmed edit is not overwritten.
  void _poll() {
    if (isClosed ||
        state.ready.isLoading ||
        _refreshing ||
        _isLoadingMore ||
        _isLoadingPrevious ||
        _journal.isPending) {
      return;
    }
    add(
      _items == null
          ? GenericListRefreshed<T, F>()
          : GenericListAllRefreshed<T, F>(),
    );
  }

  void _onSeeded(
    GenericListSeeded<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) {
    final filter = event.filter ?? _activeFilter ?? defaultFilter;
    _forgetReplacedQuery(filter);
    // The snapshot stands in for the first load and for any fetch in flight.
    _initialized = true;
    _requestId++;
    _startSkip = 0;
    _isLoadingMore = false;
    _isLoadingPrevious = false;
    _refreshing = false;
    _cursor = event.nextCursor;
    emit(
      _buildReady(
        items: event.items,
        hasMore: event.hasMore && (!usesCursor || _cursor != null),
        activeFilter: filter,
        totalCount: event.totalCount,
      ),
    );
  }

  Future<void> _onAllRefreshed(
    GenericListAllRefreshed<T, F> event,
    Emitter<AppBlocState<GenericListReady<T, F>>> emit,
  ) async {
    final loaded = _items;
    if (loaded == null) {
      return _onRefreshed(GenericListRefreshed<T, F>(), emit);
    }
    if (_refreshing) return;

    final filter = _activeFilter ?? defaultFilter;
    final wanted = loaded.length + _droppedDuplicates;
    _isLoadingMore = false;
    _isLoadingPrevious = false;
    _refreshing = true;
    emit(_buildReady(isLoading: true));
    final requestId = ++_requestId;

    final keyOf = itemKey;
    final keys = <Object>{};
    final items = <T>[];
    var rows = 0;
    var hasMore = true;
    int? total;
    String? cursor;
    _CacheEntry<T>? first;
    // Page by page, as a server may cap how much one request returns.
    do {
      final sentCursor = cursor;
      final result = await _fetchWithRetry(
        _pageFilter(filter, skip: _startSkip + rows, cursor: sentCursor),
        requestId,
      );
      if (isClosed || requestId != _requestId) return;
      switch (result) {
        case Err(:final failure):
          _refreshing = false;
          _emitFailure(
            emit,
            failure,
            _buildReady(isLoading: false, loadFailure: failure),
          );
          return;
        case Ok(:final value):
          final page = value.data ?? const [];
          rows += page.length;
          total = value.totalCount ?? total;
          cursor = value.nextCursor;
          hasMore = _hasMoreAfter(
            loadedCount: _startSkip + rows,
            pageLength: page.length,
            totalCount: total,
            nextCursor: cursor,
            sentCursor: sentCursor,
          );
          items.addAll(
            keyOf == null ? page : page.where((item) => keys.add(keyOf(item))),
          );
          first ??= _CacheEntry(page, hasMore, total, cursor, now());
      }
    } while (hasMore && rows < wanted);

    _refreshing = false;
    _cursor = cursor;
    // The cache only ever holds the list's real first page.
    if (cacheTtl != null && _startSkip == 0) _cachePut(filter, first);
    final ready = _buildReady(
      items: items,
      hasMore: hasMore,
      totalCount: total,
    );
    _droppedDuplicates = rows - items.length;
    emit(ready);
  }
}
