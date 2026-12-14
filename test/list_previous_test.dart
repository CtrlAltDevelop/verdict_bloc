import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/list_harness.dart';

class _MidBloc extends TestListBloc {
  _MidBloc({required this.start}) : super(total: 10);

  final int start;

  @override
  int get initialSkip => start;
}

void main() {
  Future<_MidBloc> loadedAt(int start) async {
    final bloc = _MidBloc(start: start)..add(const GenericListInit());
    await settle();
    return bloc;
  }

  test('starts at initialSkip and reports a previous page', () async {
    final bloc = await loadedAt(4);
    expect(bloc.ready.items, [4, 5]);
    expect(bloc.ready.hasPrevious, isTrue);
    expect(bloc.ready.hasMore, isTrue);
  });

  test('without initialSkip there is no previous page', () async {
    final bloc = TestListBloc()..add(const GenericListInit());
    await settle();
    expect(bloc.ready.hasPrevious, isFalse);
  });

  test('load previous prepends the preceding page', () async {
    final bloc = await loadedAt(4);
    bloc.add(const GenericListLoadPrevious());
    await settle();
    expect(bloc.ready.items, [2, 3, 4, 5]);
    expect(bloc.ready.hasPrevious, isTrue);

    bloc.add(const GenericListLoadPrevious());
    await settle();
    expect(bloc.ready.items, [0, 1, 2, 3, 4, 5]);
    expect(bloc.ready.hasPrevious, isFalse);
  });

  test('a short final previous page asks only for what is left', () async {
    final bloc = await loadedAt(3);
    bloc.requested.clear();
    bloc.add(const GenericListLoadPrevious());
    await settle();
    bloc.add(const GenericListLoadPrevious());
    await settle();
    expect(bloc.ready.items, [0, 1, 2, 3, 4]);
    expect(bloc.requested.map((f) => (f.skip, f.take)), [(1, 2), (0, 1)]);
  });

  test('load more continues after the prepended items', () async {
    final bloc = await loadedAt(4);
    bloc.add(const GenericListLoadPrevious());
    await settle();
    bloc.add(const GenericListLoadMore());
    await settle();
    expect(bloc.ready.items, [2, 3, 4, 5, 6, 7]);
  });

  test('a failed previous load keeps items and reports the error', () async {
    final bloc = await loadedAt(4);
    bloc.failuresLeft = 1;
    final states = <Object>[];
    final sub = bloc.stream.listen(states.add);
    bloc.add(const GenericListLoadPrevious());
    await settle();
    await sub.cancel();
    expect(
      states.whereType<AppBlocMessage<GenericListReady<int, TestFilter>>>(),
      hasLength(1),
    );
    expect(bloc.ready.items, [4, 5]);
    expect(bloc.ready.isLoadingPrevious, isFalse);
  });

  test('a refresh reloads from the first page', () async {
    final bloc = await loadedAt(4);
    bloc.add(const GenericListRefreshed());
    await settle();
    expect(bloc.ready.items, [0, 1]);
    expect(bloc.ready.hasPrevious, isFalse);
  });
}
