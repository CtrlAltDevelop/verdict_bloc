import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/gated_bloc.dart';
import 'support/list_harness.dart';

/// Pages `0 ..< total` by cursor, the cursor being the next row's number.
class _CursorBloc extends TestListBloc {
  String? sent;

  @override
  bool get usesCursor => true;

  @override
  TestFilter withCursor(TestFilter filter, String cursor) =>
      TestFilter(skip: int.parse(cursor), take: filter.take);

  @override
  Future<Result<PagedData<int>>> fetchPage(TestFilter filter) async {
    requested.add(filter);
    // Offsets are ignored: only a cursor moves past the first page.
    final from = filter.skip;
    final end = from + 2;
    return Ok(
      PagedData(
        data: [for (var i = from; i < end && i < total; i++) i],
        nextCursor: end < total ? '$end' : null,
      ),
    );
  }
}

Future<void> _send(TestListBloc bloc, GenericListEvent<int, TestFilter> event) {
  bloc.add(event);
  return settle();
}

void main() {
  test('cursor paging follows the cursor to the end', () async {
    final bloc = _CursorBloc();
    await _send(bloc, const GenericListInit());
    await _send(bloc, const GenericListLoadMore());
    await _send(bloc, const GenericListLoadMore());

    expect(bloc.ready.items, [0, 1, 2, 3, 4, 5]);
    expect(bloc.ready.hasMore, isFalse);

    await _send(bloc, const GenericListAllRefreshed());
    expect(bloc.ready.items, [0, 1, 2, 3, 4, 5]);
  });

  test('a failed append is exposed and can be retried', () async {
    final bloc = TestListBloc();
    await _send(bloc, const GenericListInit());
    bloc.failuresLeft = 1;
    await _send(bloc, const GenericListLoadMore());
    expect(bloc.ready.loadMoreFailure, testFailure);

    await _send(bloc, const GenericListLoadMoreRetried());
    expect(bloc.ready.loadMoreFailure, isNull);
    expect(bloc.ready.items, [0, 1, 2, 3]);

    bloc.requested.clear();
    await _send(bloc, const GenericListLoadMoreRetried());
    expect(bloc.requested, isEmpty);
  });

  test('invalidating the cache forces a fetch', () async {
    const a = TestFilter(skip: 1);
    const b = TestFilter(skip: 2);
    final bloc = GatedBloc(total: 20, ttl: const Duration(minutes: 1));
    for (final event in <GenericListEvent<int, TestFilter>>[
      const GenericListFilterApplied(a),
      const GenericListFilterApplied(b),
    ]) {
      await bloc.send(event);
    }
    bloc.requested.clear();

    await bloc.send(const GenericListCacheInvalidated(a));
    await bloc.send(const GenericListFilterApplied(a));
    await bloc.send(const GenericListFilterApplied(b));
    expect(bloc.requested, hasLength(1));

    await bloc.send(const GenericListCacheInvalidated());
    await bloc.send(const GenericListFilterApplied(a));
    expect(bloc.requested, hasLength(2));
  });

  test('polling refreshes until stopped', () async {
    final bloc = TestListBloc();
    await _send(bloc, const GenericListInit());
    bloc.requested.clear();

    await _send(
      bloc,
      const GenericListPollingStarted(Duration(milliseconds: 10)),
    );
    expect(bloc.requested, isNotEmpty);

    await _send(bloc, const GenericListPollingStopped());
    bloc.requested.clear();
    await settle();
    expect(bloc.requested, isEmpty);
    await bloc.close();
  });

  test('closing the bloc stops polling', () async {
    final bloc = TestListBloc();
    await _send(
      bloc,
      const GenericListPollingStarted(Duration(milliseconds: 10)),
    );
    await bloc.close();
    bloc.requested.clear();
    await settle();
    expect(bloc.requested, isEmpty);
  });

  test('a seeded list shows without a fetch', () async {
    final bloc = TestListBloc();
    await _send(
      bloc,
      const GenericListSeeded([0, 1], hasMore: true, totalCount: 6),
    );
    await _send(bloc, const GenericListInit());
    expect(bloc.requested, isEmpty);
    expect(bloc.ready.items, [0, 1]);
    expect(bloc.ready.totalCount, 6);

    await _send(bloc, const GenericListLoadMore());
    expect(bloc.ready.items, [0, 1, 2, 3]);
  });

  test('refresh-all reloads every loaded page', () async {
    final bloc = TestListBloc();
    await _send(bloc, const GenericListInit());
    await _send(bloc, const GenericListLoadMore());
    await _send(bloc, GenericListItemsUpdated((items) => [9, 9, 9, 9]));
    bloc.requested.clear();

    await _send(bloc, const GenericListAllRefreshed());

    expect(bloc.requested.map((f) => f.skip), [0, 2]);
    expect(bloc.ready.items, [0, 1, 2, 3]);
    expect(bloc.ready.hasMore, isTrue);
    expect(bloc.ready.isRefreshing, isFalse);
  });

  test('a failed refresh-all keeps the list', () async {
    final bloc = TestListBloc();
    await _send(bloc, const GenericListInit());
    await _send(bloc, const GenericListLoadMore());
    bloc.failuresLeft = 1;

    await _send(bloc, const GenericListAllRefreshed());

    expect(bloc.ready.items, [0, 1, 2, 3]);
    expect(bloc.ready.isRefreshing, isFalse);
  });

  test('sectionsBy groups the visible items in first-seen order', () {
    const ready = GenericListReady<int, TestFilter>(items: [1, 2, 3, 4]);

    expect(ready.sectionsBy((i) => i.isOdd), const [
      GenericListSection(key: true, items: [1, 3]),
      GenericListSection(key: false, items: [2, 4]),
    ]);
    expect(
      const GenericListReady<int, TestFilter>().sectionsBy((i) => i),
      isNull,
    );
  });
}
