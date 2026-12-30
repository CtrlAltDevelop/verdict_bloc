import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/gated_bloc.dart';
import 'support/list_harness.dart';

const init = GenericListInit<int, TestFilter>();

class AddBloc extends GatedBloc {
  AddBloc({super.total, super.keyed, super.ttl});

  bool throwOnFetch = false;
  bool retry = true;
  int start = 0;

  @override
  int get initialSkip => start;

  @override
  int get maxRetries => 2;

  @override
  Duration retryDelay(int attempt) => Duration.zero;

  @override
  bool shouldRetry(Failure failure, int attempt) => retry;

  @override
  int get minSearchLength => 3;

  @override
  Future<Result<PagedData<int>>> fetchPage(TestFilter filter) {
    if (throwOnFetch) throw Exception('boom');
    return super.fetchPage(filter);
  }
}

Future<AddBloc> loaded({int total = 6, Duration? ttl, int start = 0}) async {
  final bloc = AddBloc(total: total, ttl: ttl)..start = start;
  await bloc.send(init);
  addTearDown(bloc.close);
  return bloc;
}

void main() {
  test('edit helpers update, remove and upsert', () async {
    final bloc = await loaded();
    bloc.updateWhere((i) => i == 1, (i) => 10);
    await settle();
    expect(bloc.ready.items, [0, 10]);
    bloc
      ..upsertItem(5)
      ..upsertItem(7, index: 99)
      ..removeItem(10);
    await settle();
    expect(bloc.ready.items, [5, 0, 7]);
    bloc.removeWhere((i) => i > 0);
    await settle();
    expect(bloc.ready.items, [0]);
  });

  test('select by predicate, invert, and prune removed items', () async {
    final bloc = await loaded();
    await bloc.send(GenericListSelectAll(where: (i) => i == 0));
    expect(bloc.ready.selectedItems, [0]);
    expect(bloc.isSelected(0), isTrue);
    await bloc.send(const GenericListSelectAll(invert: true));
    expect(bloc.ready.selectedItems, [1]);
    bloc.removeItem(1);
    await settle();
    expect(bloc.ready.isSelecting, isFalse);
  });

  test('removeSelected rolls back on failure, keeping the selection', () async {
    final bloc = await loaded();
    await bloc.send(const GenericListSelectAll());
    final commit = Completer<Result<Object?>>();
    bloc.removeSelected((_) => commit.future);
    await settle();
    expect(bloc.ready.items, isEmpty);
    commit.complete(const Err(testFailure));
    await settle();
    expect(bloc.ready.items, [0, 1]);
    expect(bloc.ready.selectedItems, [0, 1]);
  });

  test('removing every row pages on only after the commit', () async {
    final bloc = await loaded();
    final commit = Completer<Result<Object?>>();
    await bloc.send(const GenericListSelectAll());
    bloc.removeSelected((_) => commit.future);
    await bloc.send(const GenericListNearEnd(remaining: 0));
    expect(bloc.requested, hasLength(1));
    commit.complete(const Ok(null));
    await settle();
    expect(bloc.requested, hasLength(2));
    expect(bloc.ready.selectedItems, isEmpty);
  });

  test('refreshAndWait completes when the refresh does', () async {
    final bloc = await loaded();
    bloc.gate = Completer();
    var done = false;
    final waits = Future.wait([bloc.refreshAndWait(), bloc.refreshAndWait()]);
    unawaited(waits.then((_) => done = true));
    await settle();
    expect(done, isFalse);
    bloc.gate!.complete();
    await waits;
    expect(bloc.requested, hasLength(2));
  });

  test('refreshAndWait completes when the bloc closes', () async {
    final bloc = await loaded();
    bloc.gate = Completer();
    final wait = bloc.refreshAndWait();
    await settle();
    await bloc.close();
    await wait;
  });

  test('loadFailure survives local events until a reload', () async {
    final bloc = AddBloc()..failuresLeft = 3;
    addTearDown(bloc.close);
    await bloc.send(init);
    expect(bloc.ready.loadFailure, testFailure);
    await bloc.send(const GenericListSelectionCleared());
    expect(bloc.ready.initialLoadFailed, isTrue);
    expect(bloc.ready.loadFailure, testFailure);
    await bloc.send(const GenericListRefreshed());
    expect(bloc.ready.loadFailure, isNull);
  });

  test('a local event during a refresh keeps isLoading', () async {
    final bloc = await loaded();
    bloc.gate = Completer();
    await bloc.send(const GenericListRefreshed());
    await bloc.send(const GenericListViewChanged());
    expect(bloc.ready.isLoading, isTrue);
    bloc.gate!.complete();
  });

  test('a throwing fetchPage is a failure, not a stuck list', () async {
    final errors = <Object>[];
    final previous = Bloc.observer;
    Bloc.observer = _Observer(errors);
    addTearDown(() => Bloc.observer = previous);
    final bloc = await loaded();
    bloc.throwOnFetch = true;
    await bloc.send(const GenericListRefreshed());
    expect(bloc.ready.isRefreshing, isFalse);
    expect(bloc.ready.loadFailure, isA<UnknownFailure>());
    expect(errors, isNotEmpty);
  });

  test('a throwing commit is rolled back', () async {
    final bloc = await loaded();
    await bloc.send(
      GenericListOptimisticUpdate((_) => [], () async => throw Exception('x')),
    );
    expect(bloc.ready.items, [0, 1]);
  });

  test('shouldRetry false reports at once', () async {
    final bloc = AddBloc()
      ..failuresLeft = 1
      ..retry = false;
    addTearDown(bloc.close);
    await bloc.send(init);
    expect(bloc.requested, hasLength(1));
  });

  test('short queries count as empty', () async {
    final bloc = await loaded();
    await bloc.send(const GenericListSearched('ab'));
    expect(bloc.requested, hasLength(1));
    await bloc.send(const GenericListSearched('abc'));
    expect(bloc.requested, hasLength(2));
  });

  test('a cancelled search can be searched again', () async {
    final bloc = await loaded();
    bloc.gate = Completer();
    await bloc.send(const GenericListSearched('abc'));
    await bloc.send(const GenericListCancelled());
    bloc.gate!.complete();
    bloc.gate = null;
    await bloc.send(const GenericListSearched('abc'));
    expect(bloc.ready.items, isNotNull);
  });

  test('a middle page is not cached as the first', () async {
    final bloc = await loaded(ttl: const Duration(minutes: 1), start: 2);
    await bloc.send(const GenericListFilterApplied(TestFilter()));
    expect(bloc.ready.items, [0, 1]);
    expect(bloc.ready.hasPrevious, isFalse);
  });

  test('init after a filter change is ignored', () async {
    final bloc = AddBloc();
    addTearDown(bloc.close);
    await bloc.send(const GenericListFilterApplied(TestFilter()));
    await bloc.send(init);
    expect(bloc.requested, hasLength(1));
  });

  test('a view that reads the selection follows it', () async {
    final bloc = await loaded();
    await bloc.send(GenericListViewChanged(where: bloc.isSelected));
    expect(bloc.ready.visibleItems, isEmpty);
    await bloc.send(const GenericListSelectionToggled(1));
    expect(bloc.ready.visibleItems, [1]);
  });

  test('removeSelected twice commits once', () async {
    final bloc = await loaded();
    final commit = Completer<Result<Object?>>();
    final sent = <List<int>>[];
    Future<Result<Object?>> delete(List<int> items) {
      sent.add(items);
      return commit.future;
    }

    await bloc.send(const GenericListSelectionToggled(0));
    bloc.removeSelected(delete);
    await settle();
    bloc.removeSelected(delete);
    await settle();
    expect(sent, [
      [0],
    ]);
    commit.complete(const Err(testFailure));
    await settle();
    // Once it has settled, the same items can be tried again.
    bloc.removeSelected((items) async {
      sent.add(items);
      return const Ok(null);
    });
    await settle();
    expect(sent, hasLength(2));
    expect(bloc.ready.items, [1]);
  });

  test('removeSelected deselects an item outside the loaded rows', () async {
    final bloc = await loaded();
    await bloc.send(const GenericListSelectionToggled(5));
    bloc.removeSelected((_) async => const Ok(null));
    await settle();
    expect(bloc.ready.isSelecting, isFalse);
  });

  test('a local edit keeps counting rows dropped by itemKey', () async {
    final bloc = _OverlapBloc();
    addTearDown(bloc.close);
    await bloc.send(init);
    await bloc.send(const GenericListLoadMore());
    bloc.updateWhere((i) => i == 0, (i) => 100);
    await settle();
    await bloc.send(const GenericListLoadMore());
    expect(bloc.requested.map((f) => f.skip), [0, 2, 4]);
  });

  test('emit.reportSuccess reports then settles', () async {
    final bloc = _ReportBloc();
    final states = bloc.stream.take(2).toList();
    bloc.add(const AppInit());
    final [message, settled] = await states;
    expect(message.kind, AppBlocStateKind.success);
    expect(message.feedbackMessage, 'ok');
    expect(settled, const _Ready(1));
    await bloc.close();
  });

  Widget app(AddBloc bloc, Widget child) => Directionality(
    textDirection: TextDirection.ltr,
    child: BlocProvider<AddBloc>.value(value: bloc, child: child),
  );

  testWidgets('GenericListView separators and end row', (tester) async {
    final bloc = AddBloc(total: 2);
    bloc.add(init);
    await tester.pumpWidget(
      app(
        bloc,
        GenericListView<AddBloc, int, TestFilter>(
          itemBuilder: (_, i) => Text('item $i'),
          separatorBuilder: (_) => const Text('sep'),
          endBuilder: (_) => const Text('end'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('sep'), findsOneWidget);
    expect(find.text('end'), findsOneWidget);
    await tester.runAsync(bloc.close);
  });

  testWidgets('GenericListSliver shows placeholders and pages', (tester) async {
    final bloc = AddBloc();
    await tester.pumpWidget(
      app(
        bloc,
        CustomScrollView(
          slivers: [
            GenericListSliver<AddBloc, int, TestFilter>(
              itemBuilder: (_, i) => Text('item $i'),
              padding: const EdgeInsets.all(4),
            ),
          ],
        ),
      ),
    );
    expect(find.text('Loading…'), findsOneWidget);
    bloc.add(init);
    await tester.pumpAndSettle();
    expect(find.text('item 5'), findsOneWidget);
    await tester.runAsync(bloc.close);
  });

  testWidgets('a view that hides every loaded row keeps paging', (
    tester,
  ) async {
    final bloc = AddBloc();
    bloc
      ..add(init)
      ..add(GenericListViewChanged(where: (i) => i == 5));
    await tester.pumpWidget(
      app(
        bloc,
        GenericListView<AddBloc, int, TestFilter>(
          itemBuilder: (_, i) => Text('item $i'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('item 5'), findsOneWidget);
    await tester.runAsync(bloc.close);
  });

  testWidgets('AppBlocBuilder and callback feedback', (tester) async {
    final seen = <String>[];
    final bloc = _ReportBloc();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: AppBlocFeedback(
          delegate: AppBlocFeedbackCallbacks(success: (_, m) => seen.add(m)),
          child: BlocProvider.value(
            value: bloc,
            child: AppBlocListener<_ReportBloc, AppBlocState<_Ready>>(
              child: AppBlocBuilder<_ReportBloc, AppBlocState<_Ready>, _Ready>(
                builder: (_, ready) => Text('${ready.n}'),
              ),
            ),
          ),
        ),
      ),
    );
    bloc.add(const AppInit());
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    expect(seen, ['ok']);
    await tester.runAsync(bloc.close);
  });
}

/// Every page after the first repeats the last row of the one before.
class _OverlapBloc extends GatedBloc {
  _OverlapBloc() : super(total: 10, keyed: true);

  @override
  Future<Result<PagedData<int>>> fetchPage(TestFilter filter) async {
    requested.add(filter);
    final from = filter.skip == 0 ? 0 : filter.skip - 1;
    return Ok(PagedData(data: [from, from + 1], totalCount: total));
  }
}

final class _Ready extends AppBlocState<_Ready> {
  const _Ready(this.n);

  final int n;

  @override
  _Ready get ready => this;

  @override
  List<Object?> get props => [n];
}

class _ReportBloc extends Bloc<AppEvent, AppBlocState<_Ready>> {
  _ReportBloc() : super(const _Ready(0)) {
    on<AppInit>((_, emit) => emit.reportSuccess(const _Ready(1), 'ok'));
  }
}

class _Observer extends BlocObserver {
  _Observer(this.errors);

  final List<Object> errors;

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    errors.add(error);
    super.onError(bloc, error, stackTrace);
  }
}
