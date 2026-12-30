part of 'generic_list_bloc.dart';

/// Events accepted by [GenericListBloc], over items [T] and filter [F].
sealed class GenericListEvent<T, F> extends Equatable {
  /// Creates an event.
  const GenericListEvent();

  @override
  List<Object?> get props => [];
}

/// Loads the first page using [GenericListBloc.defaultFilter].
///
/// Ignored after the first time, so dispatching it from a widget that
/// rebuilds is safe.
final class GenericListInit<T, F> extends GenericListEvent<T, F> {
  /// Creates the initial-load event.
  const GenericListInit();
}

/// Reloads the first page, keeping the active filter.
final class GenericListRefreshed<T, F> extends GenericListEvent<T, F> {
  /// Creates the refresh event.
  const GenericListRefreshed();
}

/// Appends the next page.
///
/// Ignored when a page is already in flight, when nothing has loaded yet, or
/// when the last page came back short.
final class GenericListLoadMore<T, F> extends GenericListEvent<T, F> {
  /// Creates the load-more event.
  const GenericListLoadMore();
}

/// Applies [filter] and reloads from the first page.
///
/// If the caller already fetched the results — a filter sheet that previews
/// its own count, say — pass them as [prefetchedItems] with the matching
/// [prefetchedHasMore] and [prefetchedTotalCount] and the bloc adopts them
/// instead of refetching.
final class GenericListFilterApplied<T, F> extends GenericListEvent<T, F> {
  /// Creates the filter-applied event.
  const GenericListFilterApplied(
    this.filter, {
    this.prefetchedItems,
    this.prefetchedHasMore = false,
    this.prefetchedTotalCount,
    this.prefetchedNextCursor,
  });

  /// The filter to apply.
  final F filter;

  /// Results the caller already fetched for [filter], if any.
  final List<T>? prefetchedItems;

  /// Whether [prefetchedItems] is a full page with more behind it.
  final bool prefetchedHasMore;

  /// Server-reported total for [filter], if the caller has it.
  final int? prefetchedTotalCount;

  /// The cursor after [prefetchedItems], for a
  /// [GenericListBloc.usesCursor] bloc.
  final String? prefetchedNextCursor;

  @override
  List<Object?> get props => [
    filter,
    prefetchedItems,
    prefetchedHasMore,
    prefetchedTotalCount,
    prefetchedNextCursor,
  ];
}

/// Rewrites the loaded items in place, without a fetch.
///
/// For a local edit — removing a deleted item, toggling a flag the server
/// already confirmed — that doesn't warrant refetching the page. Ignored
/// before anything has loaded.
final class GenericListItemsUpdated<T, F> extends GenericListEvent<T, F> {
  /// Creates an event that replaces the loaded items with
  /// `updater(current items)`.
  const GenericListItemsUpdated(this.updater);

  /// Returns the new items from the currently loaded ones.
  final List<T> Function(List<T> items) updater;

  @override
  List<Object?> get props => [updater];
}

/// Searches for [query], after waiting [GenericListBloc.searchDebounce] for
/// further keystrokes. Only the last query in a burst is fetched.
///
/// The bloc must override [GenericListBloc.withQuery] to put the query into
/// its filter. A query equal to the current one is ignored.
final class GenericListSearched<T, F> extends GenericListEvent<T, F> {
  /// Creates a search event.
  const GenericListSearched(this.query);

  /// The text to search for.
  final String query;

  @override
  List<Object?> get props => [query];
}

/// Reports how many items remain below the viewport, for infinite scroll.
///
/// Loads the next page once [remaining] is within
/// [GenericListBloc.prefetchThreshold], so it arrives before the user hits
/// the end. Dispatch it freely from a scroll listener or `itemBuilder`: after
/// a failed append it is ignored until a [GenericListLoadMore] or a reload.
final class GenericListNearEnd<T, F> extends GenericListEvent<T, F> {
  /// Creates a near-end event.
  const GenericListNearEnd({required this.remaining});

  /// Items still below the last visible one.
  final int remaining;

  @override
  List<Object?> get props => [remaining];
}

/// Applies [apply] to the items at once, then runs [commit] on the server.
///
/// If [commit] returns an error, this change is undone and the failure is
/// reported. Pages appended and edits made meanwhile are kept, by replaying
/// them over the earlier items, so [apply] and any
/// [GenericListItemsUpdated.updater] should be pure. A refresh or filter
/// change in between replaces the list, and nothing is undone.
final class GenericListOptimisticUpdate<T, F> extends GenericListEvent<T, F> {
  /// Creates an optimistic update.
  const GenericListOptimisticUpdate(this.apply, this.commit);

  /// Returns the new items from the currently loaded ones.
  final List<T> Function(List<T> items) apply;

  /// The server call that makes the change permanent.
  final Future<Result<Object?>> Function() commit;

  @override
  List<Object?> get props => [apply, commit];
}

/// Abandons the fetch in flight: its response is discarded and loading flags
/// clear. Loaded items are kept.
final class GenericListCancelled<T, F> extends GenericListEvent<T, F> {
  /// Creates a cancel event.
  const GenericListCancelled();
}

/// Sets a local filter and ordering over the loaded items, without a fetch.
///
/// Read the result from [GenericListReady.visibleItems]. Each event replaces
/// the previous view; dispatch it with no arguments to clear it. The view only
/// covers pages already loaded — use [GenericListFilterApplied] to filter on
/// the server.
final class GenericListViewChanged<T, F> extends GenericListEvent<T, F> {
  /// Creates a view change.
  const GenericListViewChanged({this.where, this.sortBy});

  /// Keeps only the items it returns `true` for.
  final bool Function(T item)? where;

  /// Orders the kept items, like a [List.sort] comparator.
  final int Function(T a, T b)? sortBy;

  @override
  List<Object?> get props => [where, sortBy];
}

/// Selects [item], or deselects it if already selected.
///
/// Items are matched by [GenericListBloc.itemKey] when set, otherwise by
/// equality.
final class GenericListSelectionToggled<T, F> extends GenericListEvent<T, F> {
  /// Creates a toggle for [item].
  const GenericListSelectionToggled(this.item);

  /// The item to toggle.
  final T item;

  @override
  List<Object?> get props => [item];
}

/// Selects every item the local view shows
/// ([GenericListReady.visibleItems]), replacing the selection.
///
/// [where] narrows it to matching items, and [invert] toggles those items
/// instead, leaving the rest of the selection alone.
final class GenericListSelectAll<T, F> extends GenericListEvent<T, F> {
  /// Creates a select-all event.
  const GenericListSelectAll({this.where, this.invert = false});

  /// Which visible items to act on; all of them if `null`.
  final bool Function(T item)? where;

  /// Whether to toggle each item rather than select it.
  final bool invert;

  @override
  List<Object?> get props => [where, invert];
}

/// Deselects everything. A [GenericListFilterApplied] does the same.
final class GenericListSelectionCleared<T, F> extends GenericListEvent<T, F> {
  /// Creates a clear-selection event.
  const GenericListSelectionCleared();
}

/// Prepends the page before the first loaded item.
///
/// For a list that starts mid-way ([GenericListBloc.initialSkip]) — a deep
/// link, a restored scroll position. Ignored when nothing precedes the loaded
/// items, when a fetch is in flight, or before anything has loaded.
final class GenericListLoadPrevious<T, F> extends GenericListEvent<T, F> {
  /// Creates a load-previous event.
  const GenericListLoadPrevious();
}

/// Tries a failed append again. Ignored when
/// [GenericListReady.loadMoreFailure] is `null`.
final class GenericListLoadMoreRetried<T, F> extends GenericListEvent<T, F> {
  /// Creates a load-more retry event.
  const GenericListLoadMoreRetried();
}

/// Drops the cached first page of [filter], or every cached page when
/// [filter] is `null`. Nothing is refetched.
final class GenericListCacheInvalidated<T, F> extends GenericListEvent<T, F> {
  /// Creates a cache invalidation.
  const GenericListCacheInvalidated([this.filter]);

  /// The filter to forget, or `null` for all of them.
  final F? filter;

  @override
  List<Object?> get props => [filter];
}

/// Dispatches [GenericListAllRefreshed] every [interval] until
/// [GenericListPollingStopped] or the bloc closes.
///
/// A tick is skipped while a fetch or an optimistic update is in flight. Each
/// failed poll is reported like any failed refresh.
final class GenericListPollingStarted<T, F> extends GenericListEvent<T, F> {
  /// Creates a start-polling event. An [interval] that is not positive only
  /// stops any polling.
  const GenericListPollingStarted(this.interval);

  /// The time between polls.
  final Duration interval;

  @override
  List<Object?> get props => [interval];
}

/// Stops polling.
final class GenericListPollingStopped<T, F> extends GenericListEvent<T, F> {
  /// Creates a stop-polling event.
  const GenericListPollingStopped();
}

/// Shows [items] saved earlier, without a fetch, as if they had been loaded.
///
/// For restoring a list from disk or navigation state. A later
/// [GenericListInit] is ignored and any fetch in flight is discarded; follow
/// with [GenericListAllRefreshed] to bring the snapshot up to date.
final class GenericListSeeded<T, F> extends GenericListEvent<T, F> {
  /// Creates a seed event.
  const GenericListSeeded(
    this.items, {
    this.filter,
    this.hasMore = false,
    this.totalCount,
    this.nextCursor,
  });

  /// The snapshot, starting at the beginning of the list.
  final List<T> items;

  /// The filter that produced [items]; the active or default one if `null`.
  final F? filter;

  /// Whether more follows [items].
  final bool hasMore;

  /// Server-reported total, if saved with the snapshot.
  final int? totalCount;

  /// The cursor after [items], for a [GenericListBloc.usesCursor] bloc.
  final String? nextCursor;

  @override
  List<Object?> get props => [items, filter, hasMore, totalCount, nextCursor];
}

/// Reloads everything loaded so far, a page at a time, rather than dropping
/// back to the first page as [GenericListRefreshed] does.
///
/// The list is replaced once all pages arrive; if one fails, it is left as it
/// was.
final class GenericListAllRefreshed<T, F> extends GenericListEvent<T, F> {
  /// Creates a refresh-all event.
  const GenericListAllRefreshed();
}
