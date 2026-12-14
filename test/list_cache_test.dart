import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/list_harness.dart';

class _CachedBloc extends TestListBloc {
  _CachedBloc({this.ttl});

  final Duration? ttl;
  DateTime clock = DateTime(2026);

  @override
  Duration? get cacheTtl => ttl;

  @override
  DateTime now() => clock;
}

const _a = TestFilter(skip: 100);
const _b = TestFilter(skip: 200);

Future<_CachedBloc> _visited(Duration? ttl) async {
  final bloc = _CachedBloc(ttl: ttl);
  bloc.add(const GenericListFilterApplied<int, TestFilter>(_a));
  await settle();
  bloc.add(const GenericListFilterApplied<int, TestFilter>(_b));
  await settle();
  bloc.requested.clear();
  return bloc;
}

void main() {
  test('a fresh cached filter is shown without a fetch', () async {
    final bloc = await _visited(const Duration(minutes: 1));
    bloc.clock = bloc.clock.add(const Duration(seconds: 30));

    bloc.add(const GenericListFilterApplied<int, TestFilter>(_a));
    await settle();

    expect(bloc.requested, isEmpty);
    expect(bloc.ready.items, [0, 1]);
    expect(bloc.ready.activeFilter, _a);
    expect(bloc.ready.isRefreshing, isFalse);
  });

  test('a stale cached filter shows at once and revalidates', () async {
    final bloc = await _visited(const Duration(minutes: 1));
    bloc.clock = bloc.clock.add(const Duration(minutes: 2));
    final states = <GenericListReady<int, TestFilter>>[];
    final sub = bloc.stream.listen((s) => states.add(s.ready));

    bloc.add(const GenericListFilterApplied<int, TestFilter>(_a));
    await settle();
    await sub.cancel();

    expect(states.first.items, [0, 1]);
    expect(states.first.isRefreshing, isTrue);
    expect(bloc.requested, hasLength(1));
    expect(bloc.ready.isRefreshing, isFalse);
  });

  test('without a ttl every filter change fetches', () async {
    final bloc = await _visited(null);
    bloc.add(const GenericListFilterApplied<int, TestFilter>(_a));
    await settle();
    expect(bloc.requested, hasLength(1));
  });

  test('a failed revalidation keeps the cached items', () async {
    final bloc = await _visited(const Duration(minutes: 1));
    bloc.clock = bloc.clock.add(const Duration(minutes: 2));
    bloc.failuresLeft = 1;

    bloc.add(const GenericListFilterApplied<int, TestFilter>(_a));
    await settle();

    expect(bloc.ready.items, [0, 1]);
    expect(bloc.ready.isRefreshing, isFalse);
  });
}
