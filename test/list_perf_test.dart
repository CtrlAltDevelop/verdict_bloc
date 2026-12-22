import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/gated_bloc.dart';
import 'support/list_harness.dart';

class _SmallCache extends GatedBloc {
  _SmallCache() : super(total: 100, ttl: const Duration(minutes: 1));

  @override
  int get maxCacheEntries => 2;
}

void main() {
  test('visibleItems is computed once per state', () {
    var calls = 0;
    final state = GenericListReady<int, TestFilter>(
      items: const [3, 1, 2],
      viewWhere: (i) {
        calls++;
        return i > 1;
      },
      viewSortBy: (a, b) => a.compareTo(b),
    );

    expect(state.visibleItems, [2, 3]);
    expect(identical(state.visibleItems, state.visibleItems), isTrue);
    expect(calls, 3);
  });

  test('the cache evicts the least recently used filter', () async {
    const a = TestFilter(skip: 1);
    const b = TestFilter(skip: 2);
    const c = TestFilter(skip: 3);
    final bloc = _SmallCache();
    for (final filter in [a, b, a, c]) {
      await bloc.send(GenericListFilterApplied(filter));
    }
    bloc.requested.clear();

    await bloc.send(const GenericListFilterApplied(a));
    expect(bloc.requested, isEmpty);
    await bloc.send(const GenericListFilterApplied(b));
    expect(bloc.requested, hasLength(1));
  });

  test('scrolling does not refetch a page that just failed', () async {
    final bloc = GatedBloc();
    await bloc.send(const GenericListInit());
    bloc.failuresLeft = 1;
    await bloc.send(const GenericListNearEnd(remaining: 0));
    bloc.requested.clear();

    await bloc.send(const GenericListNearEnd(remaining: 0));
    expect(bloc.requested, isEmpty);

    await bloc.send(const GenericListLoadMore());
    expect(bloc.ready.items, [0, 1, 2, 3]);
    await bloc.send(const GenericListNearEnd(remaining: 0));
    expect(bloc.ready.items, [0, 1, 2, 3, 4, 5]);
  });
}
