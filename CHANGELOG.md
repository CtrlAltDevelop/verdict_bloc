## 2.6.0 - 2026-12-30

- **New: `updateWhere`, `removeWhere`, `removeItem`, `upsertItem`** on any
  `GenericListBloc`.
- **New: `refreshAndWait`** for `RefreshIndicator`.
- **New: `removeSelected`** (optimistic bulk delete) and **`isSelected`**.
- **New: `GenericListSelectAll(where:, invert:)`**.
- **New: `GenericListReady.loadFailure`**.
- **New: `GenericListBloc.shouldRetry`** and **`minSearchLength`**.
- **New: `GenericListSliver`**.
- **New: `separatorBuilder` and `endBuilder`** on the list widgets, and
  `scrollDirection`, `reverse`, `shrinkWrap` on `GenericListView`.
- **New: `AppBlocBuilder`**, **`AppBlocFeedbackCallbacks`** and
  `emit.reportError` / `reportSuccess` / `reportWarning` / `reportInfo`.
- **Performance:** `GenericListView` dispatches `GenericListNearEnd` only for
  rows near the end and builds no row list unless grouped; refresh-all no longer
  copies the list once per page.
- **Fixed:** a throwing `fetchPage` left the list loading, and ignoring
  refreshes, for good; a throwing `commit` was never rolled back and stopped
  polling. Both are now reported as failures.
- **Fixed:** a view or selection change during a load ended `isLoading`, and
  after a failed first load turned the retry view back into a loading one.
- **Fixed:** with `initialSkip`, a middle page was cached as the first one, and
  a cached filter kept the old offset.
- **Fixed:** `GenericListInit` after a refresh or filter change blanked it and
  loaded the default filter.
- **Fixed:** searching again for a cancelled query did nothing.
- **Fixed:** items removed by an edit stayed selected.
- **Fixed:** a local edit forgot the rows dropped by `itemKey`, shifting the
  next page's offset.
- **Changed:** an exception from `fetchPage` or `commit` is no longer an
  uncaught zone error; it is reported as an `UnknownFailure` and goes to
  `BlocObserver.onError`.
- **Changed:** without `itemKey`, an edit that changes an item's equality
  deselects it. A view that hides every loaded row loads further pages.
- **Fixed:** `GenericListView` showed the empty state, and stopped paging, when
  a view or local removal emptied the loaded rows while more pages existed.

## 2.5.1

No change to the package's API or behaviour.

- Search engines: canonical URL, clearer title, description and introduction on the published web page.
- CI: updated the GitHub Actions versions used by the workflows.

## 2.5.0

- **New: cursor paging** — override `usesCursor` and `withCursor`, and return
  `PagedData.nextCursor`.
- **New: `GenericListView`** — loading, empty, retry and footer states, with
  optional section headers.
- **New: `AppBlocListener`** and **`AppBlocSelector`**.
- **New: `GenericListReady.loadMoreFailure`** and
  `GenericListLoadMoreRetried`.
- **New: `GenericListCacheInvalidated`**, `GenericListSeeded`,
  `GenericListAllRefreshed`, `GenericListPollingStarted` /
  `GenericListPollingStopped`.
- **New: `GenericListReady.sectionsBy`** and `GenericListSection`.
- **Performance:** `visibleItems` is computed once per state; the first-page
  cache is bounded by `maxCacheEntries`.
- **Fixed:** a retry after a failed filter change asks for the new filter.
- **Fixed:** an append or prepend no longer overwrites edits made while it was
  in flight, and a prepend keeps the duplicate count used for the next offset.
- **Fixed:** a query replaced by a filter can be searched again.
- **Fixed:** a failed optimistic update is undone even after later changes.
- **Fixed:** local edits are no longer undone by a cached page.
- **Fixed:** a cancelled first load no longer reads as still loading.

Behaviour changes:

- `activeFilter` is the applied filter as soon as it is applied, not only once
  it has loaded.
- A first load abandoned by `GenericListCancelled` sets `initialLoadFailed`.
- `GenericListItemsUpdated.updater` and an optimistic `apply` may be run again
  during a rollback, so keep them pure.
- Any local edit clears the first-page cache.
- The cache holds 50 filters by default.
- `GenericListNearEnd` is ignored after a failed append until
  `GenericListLoadMore`, `GenericListLoadMoreRetried` or a reload.
- With a local view set, `visibleItems` is unmodifiable.
- `GenericListEvent` is sealed and has new subclasses, so an exhaustive `switch`
  over it needs the new cases.

## 2.4.0

- **New: `GenericListSearched`** — debounced search. Override `withQuery` to put
  the query in your filter; `searchDebounce` (300 ms) sets the wait. Only the
  last query in a burst is fetched; a repeat of the current query is ignored.
- **New: `GenericListNearEnd`** — infinite scroll with prefetch. Dispatch it
  with the items remaining below the viewport; the next page loads once that is
  within `prefetchThreshold` (5).
- **New: `GenericListOptimisticUpdate`** — apply a change at once, then run the
  server call; a failure restores the previous items and reports the error.
- **New: `GenericListCancelled`** — abandons the fetch in flight; its response
  is discarded and loading flags clear.
- **New: `GenericListReady.isRefreshing`** — a refresh keeps the items on
  screen and flags itself apart from a first load. A refresh dispatched while
  one is running is coalesced, and load-more waits for it.
- **New: `GenericListLoadPrevious`** and `GenericListBloc.initialSkip` — open a
  list mid-way (deep link, restored scroll) and prepend the preceding page on
  demand. `GenericListReady.hasPrevious` / `isLoadingPrevious` drive the UI;
  load-more continues after the loaded items, and a refresh restarts at 0.
- **New: `GenericListViewChanged`** — a local filter and sort over the loaded
  items, with no fetch. `where` keeps items, `sortBy` orders them; read the
  result from `GenericListReady.visibleItems` (filter first, then sort). Each
  event replaces the previous view; dispatch it with no arguments to clear it.
  `viewWhere` / `viewSortBy` expose the active view. It covers loaded pages
  only; use `GenericListFilterApplied` to filter on the server.
- **New: multi-selection** — `GenericListSelectionToggled(item)`,
  `GenericListSelectAll` (every item in `visibleItems`) and
  `GenericListSelectionCleared`. `GenericListReady.selectedItems` keeps pick
  order and `isSelecting` is true while any are selected. Items match by
  `itemKey` when set, otherwise by equality. `GenericListFilterApplied` clears
  the selection.
- **New: stale-while-revalidate first-page cache** — override `cacheTtl`
  (`null`, no cache, by default). `GenericListFilterApplied` for a filter seen
  before shows its cached first page at once: a fresh entry is used as is, a
  stale one is shown while a refetch runs (`isRefreshing`). Entries are keyed
  by filter (give it value equality) and never evicted. `now()` is the clock,
  overridable in tests.
- **New: retry with exponential backoff** — override `maxRetries` (default `0`,
  no retry) to retry a failed page fetch before reporting the failure.
  `retryDelay(attempt)` waits 500 ms, 1 s, 2 s, ... by default; override it for
  another schedule. Retrying stops once the request is superseded or cancelled.
- **Faster: `GenericListItemsUpdated`** skips the emit (and the deep list
  comparison) when the updater returns the same list instance.
- All additions are backward compatible.

## 2.3.1

- Licensed under BSD-3-Clause. Requires a newer Dart SDK and Flutter; dependencies upgraded. No change to the public API.

## 2.3.0

- **New: `GenericListBloc.itemKey`.** Override it to give items an identity and
  an appended page drops anything already loaded — offset paging repeats rows
  when the server's data shifts between requests. The next offset still counts
  the dropped rows, so a page of nothing but repeats cannot stall paging.
- **Faster appends.** Keys are kept as a set extended one page at a time, so
  de-duplicating costs the page, not the list. A page with nothing new now
  reuses the loaded list instead of copying it.
- **`verdict` is floored at 2.3.1**, up from 2.2.0 — additive releases only.
- The AGPL-3.0 license replaces MIT.
- The example is published to GitHub Pages:
  https://ctrlaltdevelop.github.io/verdict_bloc/

## 2.2.0

- **New: `GenericListItemsUpdated`** rewrites the loaded items in place —
  removing a deleted item, toggling a flag the server already confirmed —
  without refetching the page.
- Adds a `publish.yml` workflow that publishes to pub.dev from a GitHub
  release, matching the other packages here.
- **`verdict` is floored at 2.2.0**, up from 2.0.0 — both intermediate
  releases are additive only, so this is not a breaking change for consumers.
- The example now runs on `material_ui` instead of `flutter/material`.

## 2.0.1

Documentation only — no API or behaviour change. The README install snippet still
pointed at the 1.x range; it now shows `>=2.0.1 <3.0.0`. The example app now
depends on `verdict` 2.0.0, matching the package.

## 2.0.0

- **Breaking: requires `verdict` 2.0.0** (`>=2.0.0 <3.0.0`), up from
  `>=1.1.0 <2.0.0`. Consumers must move to verdict 2 alongside this release.
- **`equatable` is floored at 3.0.0**, up from 2.0.5.
- **The SDK floor moves to Dart 3.12.0 / Flutter 3.44.0**, from Dart 3.0.0 /
  Flutter 3.10.0. This is the floor every package here is gated on rather than
  something the code needs.
- `flutter_bloc` is floored at 9.0.0 and `bloc_test` at 10.0.0 — the majors
  that are current on this SDK.
- Dependency bounds are explicit ranges rather than carets — a floor that
  resolves on the supported SDK, the next major as the ceiling — so a consumer
  already on an older version in the same major is not forced to move.
- CI moved to the shared reusable workflow in CtrlAltDevelop/ci-workflows:
  formatting, `analyze --fatal-infos`, the tests, the example, a changelog
  entry per version, and a pana score with no points lost — the same gate
  across every package here.
- The README carries the pub, pub points, CI and licence badges the other
  packages here carry.

## 1.1.1

Documentation only — no API or behaviour change. The CHANGELOG and README now
state the toolchain floor (Dart 3.0 / Flutter 3.10) and the widened dependency
ranges that 1.1.0 actually shipped, including `flutter_bloc` 8 support.

## 1.1.0

Lowers the minimum toolchain from Dart 3.13 / Flutter 3.47 to **Dart 3.0 /
Flutter 3.10**, and widens every dependency to a range instead of a caret pin:

| Dependency     | Was       | Now                |
| -------------- | --------- | ------------------ |
| `equatable`    | `^2.1.0`  | `>=2.0.5 <3.0.0`   |
| `flutter_bloc` | `^9.1.1`  | `>=8.1.0 <10.0.0`  |
| `verdict`      | `^1.0.0`  | `>=1.1.0 <2.0.0`   |

Dart 3.0 is the package's real floor — it uses sealed classes, class modifiers
and pattern matching, and nothing newer. `flutter_bloc` 8 is now supported
alongside 9. The whole suite is verified against the lowest allowed version of
every dependency as well as the highest, and CI runs both.

This requires `verdict` 1.1.0, which lowered its own floor to Dart 3.0; the API
is unchanged from 1.0.0.

Adds `GenericListReady.isLoadingMore`, which is `true` only while a page is
being appended. Previously nothing in the state distinguished "another page
exists" from "another page is loading", so a footer spinner had to be keyed to
`hasMore` — which spins between fetches and keeps spinning after an append
fails. `isLoading` is unchanged and still covers a first load or a refresh.

`hasMore` now honours the server's `totalCount` when one is reported: once the
loaded items cover the total, the list ends. A final page that came back
exactly full previously cost one extra round trip to discover it was the last.
With no reported total the behaviour is unchanged — a short page still ends the
list — and an empty page always ends it, whatever the total claims.

Both changes are additive: `GenericListReady`'s constructor gains an optional
named parameter, and existing UI keyed to `hasMore` keeps working.

## 1.0.1

Shortens the package description to pub.dev's 180-character limit and relaxes
the `verdict` dependency to `^1.0.0` so it no longer pins a single version.

## 1.0.0

Raises the minimum toolchain to Dart 3.13.0 and Flutter 3.47.0. Projects still
on an older SDK should stay on 0.1.0, which they continue to resolve to.

`Result`, `Failure`, `FailureMapper`, `guard` / `guardSync` and `failureOrigin`
are no longer vendored here — they now come from
[`verdict`](https://pub.dev/packages/verdict) 1.0.0, which this package
re-exports in full. No import changes are needed: the names are still reachable
from `package:verdict_bloc/verdict_bloc.dart`, and the types are unchanged.

The upside is that the types are now *shared* rather than merely identical. A
pure-Dart layer depending on `verdict` produces `Failure`s your blocs accept
directly — previously the two packages' types were deliberately independent and
could not be mixed.

## 0.1.0

Initial release.

The package is self-contained — it carries its own `Result` and `Failure` and
depends on no other package for them. The sibling package
[`verdict`](https://pub.dev/packages/verdict) offers the same two types
without Flutter, for pure-Dart code. They are deliberately independent: a
`Failure` from one is not a `Failure` from the other.

- `AppBlocState<R>` — base state whose `ready` data is always available, so
  transient states never blank the screen.
- `AppBlocMessage<R>` — one transient state for error, success, warning and
  info reports, carrying the previous ready snapshot.
- `AppEvent`, `AppInit`, `AppRefresh` — common event bases.
- `AppBlocFeedbackDelegate` and `AppBlocFeedback` — install one implementation
  above your navigator to decide how reports are rendered; the package ships
  no error UI of its own.
- `AppBlocConsumer` — builds from ready data and routes transient states to
  the delegate.
- `AppBlocPage` — a screen base that also provides the bloc.
- `GenericListBloc<T, F>` with `PagedData<T>` and `GenericListReady<T, F>` —
  paginated, filterable, refreshable lists from three overrides, with
  out-of-order responses discarded.
- `Result<T>` / `Ok` / `Err` / `Unit`, the sealed `Failure` hierarchy, the
  `FailureMapper` composition seam, `guard` / `guardSync` and `failureOrigin`.
