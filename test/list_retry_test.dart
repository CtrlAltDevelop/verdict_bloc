import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/list_harness.dart';

class _RetryBloc extends TestListBloc {
  _RetryBloc({this.retries = 2});

  final int retries;
  final List<int> attempts = [];

  @override
  int get maxRetries => retries;

  @override
  Duration retryDelay(int attempt) {
    attempts.add(attempt);
    return const Duration(milliseconds: 1);
  }
}

void main() {
  test('retries a failed first load and then succeeds silently', () async {
    final bloc = _RetryBloc()..failuresLeft = 2;
    final states = <Object>[];
    final sub = bloc.stream.listen(states.add);

    bloc.add(const GenericListInit());
    await settle();
    await sub.cancel();

    expect(bloc.requested, hasLength(3));
    expect(bloc.attempts, [0, 1]);
    expect(bloc.ready.items, [0, 1]);
    expect(
      states.whereType<AppBlocMessage<GenericListReady<int, TestFilter>>>(),
      isEmpty,
    );
  });

  test('reports the failure once retries are exhausted', () async {
    final bloc = _RetryBloc(retries: 1)..failuresLeft = 5;
    final states = <Object>[];
    final sub = bloc.stream.listen(states.add);

    bloc.add(const GenericListInit());
    await settle();
    await sub.cancel();

    expect(bloc.requested, hasLength(2));
    expect(
      states.whereType<AppBlocMessage<GenericListReady<int, TestFilter>>>(),
      hasLength(1),
    );
    expect(bloc.ready.initialLoadFailed, isTrue);
  });

  test('retries a failed load-more too', () async {
    final bloc = _RetryBloc();
    bloc.add(const GenericListInit());
    await settle();
    bloc
      ..failuresLeft = 1
      ..add(const GenericListLoadMore());
    await settle();
    expect(bloc.ready.items, [0, 1, 2, 3]);
  });

  test('does not retry by default', () async {
    final bloc = TestListBloc()..failuresLeft = 1;
    bloc.add(const GenericListInit());
    await settle();
    expect(bloc.requested, hasLength(1));
    expect(bloc.ready.initialLoadFailed, isTrue);
  });

  test('a cancel during the backoff stops further retries', () async {
    final bloc = _RetryBloc(retries: 5)..failuresLeft = 5;
    bloc.add(const GenericListInit());
    await Future<void>.delayed(Duration.zero);
    bloc.add(const GenericListCancelled());
    await settle();
    expect(bloc.requested.length, lessThan(3));
  });
}
