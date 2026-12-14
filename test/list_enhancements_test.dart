import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

class _Filter {
  const _Filter({this.query = '', this.skip = 0, this.take = 0});

  final String query;
  final int skip;
  final int take;

  _Filter copyWith({String? query, int? skip, int? take}) => _Filter(
    query: query ?? this.query,
    skip: skip ?? this.skip,
    take: take ?? this.take,
  );
}

const _failure = NetworkFailure(title: 'x', message: 'offline');

class _Bloc extends GenericListBloc<int, _Filter> {
  _Bloc({this.gate});

  /// When set, every fetch waits for it, so tests can hold a request open.
  Completer<void>? gate;
  final List<_Filter> requested = [];

  @override
  int get pageSize => 2;

  @override
  Duration get searchDebounce => const Duration(milliseconds: 20);

  @override
  int get prefetchThreshold => 2;

  @override
  _Filter get defaultFilter => const _Filter();

  @override
  _Filter withPaging(_Filter filter, {required int skip, required int take}) =>
      filter.copyWith(skip: skip, take: take);

  @override
  _Filter withQuery(_Filter filter, String query) =>
      filter.copyWith(query: query);

  @override
  Future<Result<PagedData<int>>> fetchPage(_Filter filter) async {
    requested.add(filter);
    await gate?.future;
    final start = filter.skip;
    return Ok(
      PagedData(
        data: [for (var i = start; i < start + 2 && i < 6; i++) i],
        totalCount: 6,
      ),
    );
  }
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 80));

GenericListReady<int, _Filter> _ready(_Bloc b) => b.state.ready;

void main() {
  group('search', () {
    test(
      'debounces rapid queries into one fetch with the last query',
      () async {
        final bloc = _Bloc();
        bloc.add(const GenericListInit());
        await _settle();
        bloc.requested.clear();

        bloc
          ..add(const GenericListSearched('a'))
          ..add(const GenericListSearched('ab'))
          ..add(const GenericListSearched('abc'));
        await _settle();

        expect(bloc.requested.map((f) => f.query), ['abc']);
        expect(_ready(bloc).activeFilter!.query, 'abc');
        await bloc.close();
      },
    );

    test('ignores a query equal to the active one', () async {
      final bloc = _Bloc();
      bloc
        ..add(const GenericListInit())
        ..add(const GenericListSearched(''));
      await _settle();
      expect(bloc.requested, hasLength(1));
      await bloc.close();
    });

    test('closing cancels a pending search', () async {
      final bloc = _Bloc();
      bloc.add(const GenericListSearched('z'));
      await Future<void>.delayed(Duration.zero);
      await bloc.close();
      await _settle();
      expect(bloc.requested, isEmpty);
    });
  });

  group('prefetch', () {
    test('near-end event loads more once within threshold', () async {
      final bloc = _Bloc();
      bloc.add(const GenericListInit());
      await _settle();

      bloc.add(const GenericListNearEnd(remaining: 5));
      await _settle();
      expect(_ready(bloc).items, [0, 1]);

      bloc.add(const GenericListNearEnd(remaining: 2));
      await _settle();
      expect(_ready(bloc).items, [0, 1, 2, 3]);
      await bloc.close();
    });
  });

  group('optimistic update', () {
    test('applies immediately and keeps it when commit succeeds', () async {
      final bloc = _Bloc();
      bloc.add(const GenericListInit());
      await _settle();

      bloc.add(
        GenericListOptimisticUpdate<int, _Filter>(
          (items) => [...items, 99],
          () async => const Ok(null),
        ),
      );
      await _settle();
      expect(_ready(bloc).items, [0, 1, 99]);
      await bloc.close();
    });

    test('rolls back and reports when commit fails', () async {
      final bloc = _Bloc();
      bloc.add(const GenericListInit());
      await _settle();
      final states = <Object>[];
      final sub = bloc.stream.listen(states.add);

      bloc.add(
        GenericListOptimisticUpdate<int, _Filter>(
          (items) => [...items, 99],
          () async => const Err(_failure),
        ),
      );
      await _settle();

      expect(_ready(bloc).items, [0, 1]);
      expect(
        states.whereType<AppBlocMessage<GenericListReady<int, _Filter>>>(),
        hasLength(1),
      );
      await sub.cancel();
      await bloc.close();
    });
  });

  group('cancellation', () {
    test('cancel discards an in-flight response and clears loading', () async {
      final gate = Completer<void>();
      final bloc = _Bloc(gate: gate);
      bloc.add(const GenericListInit());
      await Future<void>.delayed(Duration.zero);
      expect(_ready(bloc).isLoading, isTrue);

      bloc.add(const GenericListCancelled());
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      await _settle();

      expect(_ready(bloc).isLoading, isFalse);
      expect(_ready(bloc).items, isNull);
      await bloc.close();
    });

    test('a new search cancels the previous in-flight fetch', () async {
      final bloc = _Bloc();
      bloc.add(const GenericListInit());
      await _settle();
      bloc
        ..add(const GenericListFilterApplied(_Filter(query: 'old')))
        ..add(const GenericListFilterApplied(_Filter(query: 'new')));
      await _settle();
      expect(_ready(bloc).activeFilter!.query, 'new');
      await bloc.close();
    });
  });

  group('refresh', () {
    test(
      'keeps items and flags isRefreshing, not a blank first load',
      () async {
        final bloc = _Bloc();
        bloc.add(const GenericListInit());
        await _settle();
        final states = <AppBlocState<GenericListReady<int, _Filter>>>[];
        final sub = bloc.stream.listen(states.add);

        bloc.add(const GenericListRefreshed());
        await _settle();

        final during = states.first.ready;
        expect(during.isRefreshing, isTrue);
        expect(during.items, [0, 1]);
        expect(_ready(bloc).isRefreshing, isFalse);
        await sub.cancel();
        await bloc.close();
      },
    );

    test('a refresh while one is running is coalesced', () async {
      final bloc = _Bloc();
      bloc.add(const GenericListInit());
      await _settle();
      bloc.requested.clear();
      bloc.gate = Completer<void>();
      bloc
        ..add(const GenericListRefreshed())
        ..add(const GenericListRefreshed());
      await Future<void>.delayed(const Duration(milliseconds: 10));
      bloc.gate!.complete();
      await _settle();
      expect(bloc.requested, hasLength(1));
      await bloc.close();
    });
  });

  group('state equality', () {
    test('an updater returning the same list emits nothing', () async {
      final bloc = _Bloc();
      bloc.add(const GenericListInit());
      await _settle();
      final states = <Object>[];
      final sub = bloc.stream.listen(states.add);

      bloc.add(GenericListItemsUpdated<int, _Filter>((items) => items));
      await _settle();

      expect(states, isEmpty);
      await sub.cancel();
      await bloc.close();
    });
  });
}
