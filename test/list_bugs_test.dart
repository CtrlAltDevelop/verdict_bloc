import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/gated_bloc.dart';
import 'support/list_harness.dart';

const _a = TestFilter(skip: 1);

class _PagedQueryBloc extends GatedBloc {
  @override
  TestFilter withQuery(TestFilter filter, String query) =>
      TestFilter(skip: query.length);
}

class _MidBloc extends TestListBloc {
  _MidBloc() : super(total: 20);

  @override
  int get initialSkip => 4;

  @override
  Object Function(int item)? get itemKey =>
      (i) => i;

  @override
  Future<Result<PagedData<int>>> fetchPage(TestFilter filter) async {
    // The first append repeats a loaded row, so one gets dropped.
    if (filter.skip == 6) {
      requested.add(filter);
      return const Ok(PagedData(data: [5, 6], totalCount: 20));
    }
    return super.fetchPage(filter);
  }
}

void main() {
  test('retrying a failed filter change uses the new filter', () async {
    final bloc = GatedBloc(total: 20);
    await bloc.send(const GenericListInit());
    bloc.failuresLeft = 1;
    await bloc.send(const GenericListFilterApplied(_a));
    await bloc.send(const GenericListRefreshed());

    // skip 0 is the refresh of the failed filter, which carries it through.
    expect(bloc.ready.activeFilter, _a);
  });

  test('an append keeps edits made while it was in flight', () async {
    final bloc = GatedBloc();
    await bloc.send(const GenericListInit());
    final gate = bloc.gate = Completer();
    await bloc.send(const GenericListLoadMore());
    await bloc.send(GenericListItemsUpdated((items) => [items.last]));
    gate.complete();
    await settle();

    expect(bloc.ready.items, [1, 2, 3]);
  });

  test('a prepend keeps edits made while it was in flight', () async {
    final bloc = _MidGated();
    await bloc.send(const GenericListInit());
    final gate = bloc.gate = Completer();
    await bloc.send(const GenericListLoadPrevious());
    await bloc.send(GenericListItemsUpdated((items) => [items.last]));
    gate.complete();
    await settle();

    expect(bloc.ready.items, [2, 3, 5]);
  });

  test('a prepend keeps counting dropped repeats', () async {
    final bloc = _MidBloc();
    Future<void> send(GenericListEvent<int, TestFilter> event) {
      bloc.add(event);
      return settle();
    }

    await send(const GenericListInit()); // [4, 5]
    await send(const GenericListLoadMore()); // [4, 5, 6], one dropped
    await send(const GenericListLoadPrevious()); // [2, 3, 4, 5, 6]
    await send(const GenericListLoadMore());

    expect(bloc.requested.last.skip, 8);
  });

  test('a query replaced by a filter can be searched again', () async {
    final bloc = _PagedQueryBloc();
    await bloc.send(const GenericListInit());
    await bloc.send(const GenericListSearched('ab'));
    await bloc.send(const GenericListFilterApplied(TestFilter()));
    bloc.requested.clear();
    await bloc.send(const GenericListSearched('ab'));

    expect(bloc.requested, hasLength(1));
  });

  test('a failed optimistic update rolls back after an append', () async {
    final bloc = GatedBloc();
    await bloc.send(const GenericListInit());
    final commit = Completer<Result<Object?>>();
    await bloc.send(
      GenericListOptimisticUpdate(
        (i) => [for (final n in i) n == 0 ? 100 : n],
        () => commit.future,
      ),
    );
    await bloc.send(const GenericListLoadMore());
    commit.complete(const Err(testFailure));
    await settle();

    expect(bloc.ready.items, [0, 1, 2, 3]);
  });

  test(
    'overlapping optimistic updates roll back only the failed one',
    () async {
      final bloc = GatedBloc();
      await bloc.send(const GenericListInit());
      final first = Completer<Result<Object?>>();
      final second = Completer<Result<Object?>>();
      await bloc.send(
        GenericListOptimisticUpdate((i) => [...i, 10], () => first.future),
      );
      await bloc.send(
        GenericListOptimisticUpdate((i) => [...i, 11], () => second.future),
      );
      first.complete(const Err(testFailure));
      await settle();
      expect(bloc.ready.items, [0, 1, 11]);

      second.complete(const Err(testFailure));
      await settle();
      expect(bloc.ready.items, [0, 1]);
    },
  );

  test('a local edit is not undone by a cached page', () async {
    final bloc = GatedBloc(ttl: const Duration(minutes: 1));
    await bloc.send(const GenericListFilterApplied(_a));
    await bloc.send(GenericListItemsUpdated((items) => [99]));
    await bloc.send(const GenericListFilterApplied(TestFilter()));
    bloc.requested.clear();
    await bloc.send(const GenericListFilterApplied(_a));

    expect(bloc.requested, hasLength(1));
  });

  test('a cancelled first load does not read as loading', () async {
    final bloc = GatedBloc()..gate = Completer();
    await bloc.send(const GenericListInit());
    await bloc.send(const GenericListCancelled());

    expect(bloc.ready.isLoading, isFalse);
    expect(bloc.ready.initialLoadFailed, isTrue);
  });

  test('a cancel before any load reports no failure', () async {
    final bloc = GatedBloc();
    await bloc.send(const GenericListCancelled());

    expect(bloc.ready.initialLoadFailed, isFalse);
  });
}

class _MidGated extends GatedBloc {
  _MidGated() : super(total: 20);

  @override
  int get initialSkip => 4;
}
