# verdict_bloc

<p align="center">
  <a href="https://ctrlaltdev.me/verdict_bloc/">
    <img src="https://img.shields.io/badge/%E2%96%B6_LIVE_DEMO-Try_it_in_your_browser-0175C2?style=for-the-badge&logo=flutter&logoColor=white&labelColor=0F172A" alt="Live demo: try it in your browser" height="44">
  </a>
</p>

[![pub package](https://img.shields.io/pub/v/verdict_bloc.svg)](https://pub.dev/packages/verdict_bloc)
[![pub points](https://img.shields.io/pub/points/verdict_bloc)](https://pub.dev/packages/verdict_bloc/score)
[![pub likes](https://img.shields.io/pub/likes/verdict_bloc)](https://pub.dev/packages/verdict_bloc/score)
[![CI](https://github.com/CtrlAltDevelop/verdict_bloc/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/CtrlAltDevelop/verdict_bloc/actions/workflows/ci.yml?query=branch%3Amain)
[![license: BSD-3-Clause](https://img.shields.io/badge/license-BSD--3--Clause-blue.svg)](https://github.com/CtrlAltDevelop/verdict_bloc/blob/main/LICENSE)
[![live demo](https://img.shields.io/badge/demo-live-brightgreen)](https://ctrlaltdev.me/verdict_bloc/)
[![Dart](https://img.shields.io/badge/Dart-%5E3.12-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Flutter](https://img.shields.io/badge/Flutter-%E2%89%A53.44-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![flutter_bloc](https://img.shields.io/badge/flutter__bloc-9.x-1389FD)](https://pub.dev/packages/flutter_bloc)
[![last commit](https://img.shields.io/github/last-commit/CtrlAltDevelop/verdict_bloc/main)](https://github.com/CtrlAltDevelop/verdict_bloc/commits/main)

BLoC state where **transient states carry the last known good data**.
Reporting an error or a success never blanks the screen behind it.

Plus `GenericListBloc`, which turns a paginated endpoint into a list with
first-load, pull-to-refresh, infinite scroll and filtering in about twenty
lines.

```dart
final class ProfileReady extends AppBlocState<ProfileReady> {
  const ProfileReady({this.user, this.isLoading = false});

  final User? user;
  final bool isLoading;

  @override
  ProfileReady get ready => this;

  @override
  List<Object?> get props => [user, isLoading];
}
```

## The problem it solves

The usual sealed-state hierarchy looks like `Loading | Loaded | Error`. The
moment you emit `Error`, the data is gone from the state, so the screen has
nothing to render — a failed background refresh wipes the list the user was
reading, and you end up threading "but keep the old data" through every state
class by hand.

Here, `AppBlocState<R>.ready` is **always** available. Transient states are one
type, `AppBlocMessage`, which carries the previous ready snapshot along with
the thing to report. The UI keeps rendering; the report is delivered
separately.

```dart
void _onRefresh(Refresh event, Emitter<ProfileState> emit) async {
  switch (await _getProfile()) {
    case Ok(:final value):
      emit(ProfileReady(user: value));
    case Err(:final failure):
      // The screen keeps showing state.ready — only a toast appears.
      emit(AppBlocMessage(
        previous: state.ready,
        type: MessageType.error,
        failure: failure,
      ));
      emit(state.ready);
  }
}
```

## Install

```yaml
dependencies:
  verdict_bloc: ">=2.6.0 <3.0.0"
```

Requires Dart 3.12.0 / Flutter 3.44.0 or newer, and works with `flutter_bloc`
9.

That is the whole install. `Result` and `Failure` come from
[`verdict`](https://pub.dev/packages/verdict), which this package depends on
and re-exports in full, so a single `package:verdict_bloc/verdict_bloc.dart`
import still gets you everything here.

> **Sharing the types with pure-Dart layers.** `verdict` carries no Flutter
> dependency, so a server, a CLI or a shared domain package can depend on it
> directly and hand its `Result`s straight to your blocs. Both halves of the
> app then speak in one `Failure` type — no adapter, no prefix, and
> `switch` stays exhaustive across the boundary.

## Reporting: bring your own UI

The package ships **no** error UI — a toast, a snackbar, a banner and a dialog
are all reasonable, and the copy is yours. Implement `AppBlocFeedbackDelegate`
once and install it above your navigator:

```dart
class SnackBarFeedback implements AppBlocFeedbackDelegate {
  const SnackBarFeedback();

  @override
  void onError(BuildContext context, Failure failure) {
    // Cancellation isn't an error; an expired session belongs on sign-in.
    if (failure is CancelledFailure || failure is AuthFailure) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(describe(failure))));
  }

  @override
  void onSuccess(BuildContext context, String message) { /* … */ }
  @override
  void onWarning(BuildContext context, String message) { /* … */ }
  @override
  void onInfo(BuildContext context, String message) { /* … */ }
}

AppBlocFeedback(
  delegate: const SnackBarFeedback(),
  child: MaterialApp.router(routerConfig: router),
);
```

With no delegate installed, reports are silently dropped rather than throwing —
which keeps widget tests and partially migrated apps working.

## Screens

`AppBlocPage` provides the bloc and wires everything up:

```dart
class ProfilePage extends AppBlocPage<ProfileBloc, ProfileState, ProfileReady> {
  const ProfilePage({super.key});

  @override
  ProfileBloc createBloc(BuildContext context) =>
      sl<ProfileBloc>()..add(const AppInit());

  @override
  Widget buildBody(BuildContext context, ProfileReady ready) =>
      ready.isLoading ? const LoadingView() : ProfileView(ready.user);
}
```

Override any of `onError` / `onSuccess` / `onWarning` / `onInfo` to handle
reports differently on one screen; call `super` if you also want the app-wide
behaviour.

Override `manageBloc => false` when `createBloc` returns a shared or singleton
bloc that must outlive the page. With `manageBloc: false`, `createBloc` runs on
every build of the page, so it must be a plain lookup — put no
`..add(SomeEvent())` on it, or the event fires again on each rebuild.

If you already have your own page structure, use `AppBlocConsumer` directly —
it takes a `builder` and expects a `BlocProvider` above it.

### Listening and selecting on their own

`AppBlocListener` reports transient states to the delegate without building
anything, and `AppBlocSelector` rebuilds only when one value picked from the
ready data changes:

```dart
AppBlocSelector<ProfileBloc, ProfileState, ProfileReady, String>(
  selector: (ready) => ready.name,
  builder: (context, name) => Text(name),
);
```

### Rebuild scope

`AppBlocConsumer` builds only for ready states and listens only for transient
ones, so the report and the render are cleanly separated: showing an error
does not itself rebuild the screen.

The ready state a bloc settles back on *after* a message does rebuild, and
should — that snapshot often differs from what is on screen. A failed save
clears `isSaving`, so skipping it would strand the button on a spinner.

`AppBlocState` extends `Equatable`, so list every field in `props`. Blocs drop
an emit that equals the current state, and that comparison is your `props`.

## Paginated lists

Subclass `GenericListBloc<T, F>` over your item type `T` and filter type `F`,
implement three members, and you have the whole list:

```dart
class ItemsBloc extends GenericListBloc<Item, ItemFilter> {
  ItemsBloc(this._api);

  final ItemApi _api;

  @override
  int get pageSize => 20; // optional; 20 is the default

  @override
  ItemFilter get defaultFilter => const ItemFilter();

  @override
  ItemFilter withPaging(
    ItemFilter filter, {
    required int skip,
    required int take,
  }) => filter.copyWith(skip: skip, take: take);

  @override
  Future<Result<PagedData<Item>>> fetchPage(ItemFilter filter) async =>
      (await _api.list(filter))
          .map((page) => PagedData(data: page.items, totalCount: page.total));
}
```

Then drive it with four events:

| Event                       | Effect                                          |
| --------------------------- | ----------------------------------------------- |
| `GenericListInit`           | First load; ignored after the first time         |
| `GenericListRefreshed`      | Reload page one, keeping the active filter       |
| `GenericListLoadMore`       | Append the next page                             |
| `GenericListFilterApplied`  | Apply a filter and reload from page one          |

Because `GenericListInit` is ignored after the first time, a **retry** button
after a failed first load should dispatch `GenericListRefreshed`, not `Init`.

`GenericListReady` tells the three "empty" cases apart, so your UI can render
each properly instead of showing a spinner forever:

- `items == null`, `initialLoadFailed == false` → still loading.
- `items == null`, `initialLoadFailed == true` → first load failed; show retry.
- `items == []` → loaded, genuinely empty.

It also carries `hasMore`, `isLoading`, `isLoadingMore`, `activeFilter` and the
server's `totalCount` — the last one lets a filter sheet show a result count
without a fetch of its own.

Drive a footer spinner from `isLoadingMore`, not from `hasMore`:

```dart
ListView.builder(
  itemCount: items.length + (ready.isLoadingMore ? 1 : 0),
  // …
);
```

`hasMore` only says another page *exists*, so a footer keyed to it spins
between fetches and keeps spinning after an append fails. `isLoading` covers a
first load or a refresh; appending a page sets `isLoadingMore` instead, so the
items stay on screen.

When the server reports a `totalCount`, that total decides whether another page
exists — a final page that happens to come back exactly full costs no extra
empty round trip. With no total, a short page is the only end-of-list signal.

Out-of-order responses are discarded: each fetch takes a sequence number, and
a response overtaken by a refresh or a filter change is dropped rather than
applied over newer data.

Offset paging drifts when the data moves between requests — an item inserted
while the user scrolls pushes the next page's first row onto the previous
page's last. Override `itemKey` and an appended page drops anything already
loaded, while the next offset still counts the dropped rows so paging keeps
moving forward:

```dart
@override
Object Function(Item item)? get itemKey => (item) => item.id;
```

If a filter sheet already fetched its own preview results, hand them over
instead of refetching:

```dart
bloc.add(GenericListFilterApplied(
  filter,
  prefetchedItems: preview.items,
  prefetchedHasMore: preview.hasMore,
  prefetchedTotalCount: preview.total,
));
```

### Search, prefetch, optimistic updates, cancel

| Event                           | Effect                                                   |
| ------------------------------- | -------------------------------------------------------- |
| `GenericListSearched(query)`    | Debounced search; override `withQuery` and `searchDebounce` |
| `GenericListNearEnd(remaining)` | Load the next page when within `prefetchThreshold`       |
| `GenericListOptimisticUpdate`   | Apply now, commit to the server, roll back on failure    |
| `GenericListCancelled`          | Drop the fetch in flight, keep loaded items              |
| `GenericListLoadPrevious`       | Prepend the page before the first item (see `initialSkip`) |

```dart
@override
ItemFilter withQuery(ItemFilter filter, String query) =>
    filter.copyWith(query: query);

// in itemBuilder:
bloc.add(GenericListNearEnd(remaining: items.length - index - 1));

bloc.add(GenericListOptimisticUpdate<Item, ItemFilter>(
  (items) => items.where((i) => i.id != id).toList(),
  () => api.delete(id),
));
```

To open a list mid-way, override `initialSkip`; `hasPrevious` then reports
that earlier rows exist and `GenericListLoadPrevious` prepends them
(`isLoadingPrevious` while it runs). A refresh restarts from offset 0.

A refresh keeps `items` and sets `isRefreshing` (and `isLoading`), so show a
pull-to-refresh indicator rather than a blank screen. Overlapping refreshes
are coalesced into one request.

### Local view, selection, caching, retries

| Event                          | Effect                                              |
| ------------------------------ | --------------------------------------------------- |
| `GenericListViewChanged`       | Local `where` / `sortBy` over loaded items; no args clears it |
| `GenericListSelectionToggled`  | Select or deselect one item                         |
| `GenericListSelectAll`         | Select every item in `visibleItems`                 |
| `GenericListSelectionCleared`  | Deselect everything                                 |

```dart
bloc.add(GenericListViewChanged<Item, ItemFilter>(
  where: (i) => i.active,
  sortBy: (a, b) => a.name.compareTo(b.name),
));
// Render ready.visibleItems, not ready.items.
```

`visibleItems` is `items` filtered by `viewWhere`, then sorted by `viewSortBy`.
The view only covers pages already loaded; use `GenericListFilterApplied` to
filter on the server. `selectedItems` keeps pick order, `isSelecting` says
whether any are selected, and items match by `itemKey` when set, otherwise by
equality. Applying a server filter clears the selection.

Override `cacheTtl` (default `null`, no cache) to keep each filter's first page.
`GenericListFilterApplied` for a filter seen before shows the cached page at
once: fresh entries are used as is, stale ones are shown while a refetch runs
(`isRefreshing`). The filter is the cache key, so give it value equality. The
cache keeps `maxCacheEntries` (50) filters, dropping the least recently used,
and any local edit clears it.

Override `maxRetries` (default `0`) to retry a failed page fetch before the
error is reported. `retryDelay(attempt)` doubles from 500 ms (500 ms, 1 s,
2 s, ...); override it for another schedule. A retry stops once a refresh,
filter change or `GenericListCancelled` supersedes the request.

```dart
@override
int get maxRetries => 3;

@override
Duration? get cacheTtl => const Duration(minutes: 5);
```

### GenericListView

A list with the loading, empty, retry and footer states built in. It shows
`visibleItems`, loads ahead as the end approaches, and takes a builder for each
placeholder (the defaults are plain text). Dispatch `GenericListInit` yourself,
and wrap it in an `AppBlocListener` to report failures.

```dart
GenericListView<ItemsBloc, Item, ItemFilter>(
  itemBuilder: (context, item) => ItemTile(item),
  groupBy: (item) => item.category, // optional section headers
  sectionBuilder: (context, category) => Header('$category'),
);
```

Without the widget, `ready.sectionsBy((item) => item.category)` gives the same
grouping.

### Cursors, retries, polling and snapshots

- **Cursor paging:** override `usesCursor` and `withCursor`, and return
  `PagedData.nextCursor` from `fetchPage`; `null` ends the list.
- **Failed append:** `loadMoreFailure` holds why; `GenericListLoadMoreRetried`
  tries again. `GenericListNearEnd` is ignored meanwhile.
- `GenericListAllRefreshed` reloads every loaded page instead of going back to
  the first.
- `GenericListPollingStarted(interval)` does that on a timer until
  `GenericListPollingStopped` or the bloc closes.
- `GenericListSeeded(items)` shows a saved snapshot without a fetch.
- `GenericListCacheInvalidated([filter])` drops one cached first page, or all.

### Editing, selecting and refreshing

```dart
bloc.updateWhere((i) => i.id == id, (i) => i.copyWith(done: true));
bloc.removeWhere((i) => i.done);
bloc.removeItem(item);
bloc.upsertItem(item); // replaces the match, else inserts (at the top)

bloc.add(GenericListSelectAll<Item, ItemFilter>(where: (i) => i.done));
bloc.add(const GenericListSelectAll<Item, ItemFilter>(invert: true));
bloc.isSelected(item);
bloc.removeSelected((items) => api.deleteAll(items)); // rolls back on error

RefreshIndicator(onRefresh: bloc.refreshAndWait, child: list);
```

The edits are local, like `GenericListItemsUpdated`. An edit that removes a
selected item also deselects it; override `itemKey` so that changing an item
does not count as removing it.

- `ready.loadFailure` holds why the last first load, filter change or refresh
  failed, for an error view.
- Override `shouldRetry(failure, attempt)` to retry only what can succeed.
- Override `minSearchLength` to hold searches back until the query is long
  enough.
- An exception thrown by `fetchPage` or by an optimistic `commit` is reported
  as an `UnknownFailure`, and still reaches `BlocObserver.onError`.

### Slivers, separators and other layouts

`GenericListSliver` is `GenericListView` for a `CustomScrollView`, with the
same builders:

```dart
CustomScrollView(
  slivers: [
    const SliverAppBar(title: Text('Items')),
    GenericListSliver<ItemsBloc, Item, ItemFilter>(
      itemBuilder: (context, item) => ItemTile(item),
      separatorBuilder: (context) => const Divider(),
      endBuilder: (context) => const Text("That's everything"),
    ),
  ],
);
```

`separatorBuilder` and `endBuilder` work on both. `GenericListView` also takes
`scrollDirection`, `reverse` and `shrinkWrap`.

## Smaller pieces

- `AppBlocBuilder` renders the ready data and reports nothing, for a second
  part of a screen that already has a listener.
- `AppBlocFeedbackCallbacks(error: ..., success: ...)` is a delegate made of
  functions.
- In a handler, `emit.reportError(state.ready, failure)` emits the message and
  settles in one call; so do `reportSuccess`, `reportWarning` and `reportInfo`.
  The bloc's state type has to be `AppBlocState<R>` itself.

## Example

**[Live demo](https://ctrlaltdev.me/verdict_bloc/)** — the example
app, running in your browser.

[`example/`](example) is a runnable app: a paginated list with pull-to-refresh,
infinite scroll, a filter, snackbar reporting, and an API that fails every
third request so you can watch the error path keep the list on screen.

## License

BSD-3-Clause — see [LICENSE](LICENSE).
