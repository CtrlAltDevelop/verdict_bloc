import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/list_harness.dart';

typedef _ListState = AppBlocState<GenericListReady<int, TestFilter>>;

Widget _host(TestListBloc bloc, Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: BlocProvider<TestListBloc>.value(value: bloc, child: child),
);

Widget _list({Object? Function(int item)? groupBy}) =>
    GenericListView<TestListBloc, int, TestFilter>(
      itemBuilder: (context, item) =>
          SizedBox(height: 40, child: Text('item $item')),
      groupBy: groupBy,
      sectionBuilder: groupBy == null
          ? null
          : (context, key) => Text('odd $key'),
    );

void main() {
  testWidgets('the list loads, pages to the end and shows each row', (
    tester,
  ) async {
    final bloc = TestListBloc();
    await tester.pumpWidget(_host(bloc, _list()));
    expect(find.text('Loading…'), findsOneWidget);

    bloc.add(const GenericListInit());
    await tester.pumpAndSettle();

    expect(find.text('item 5'), findsOneWidget);
  });

  testWidgets('a failed first load can be retried by tapping', (tester) async {
    final bloc = TestListBloc()..failuresLeft = 1;
    await tester.pumpWidget(_host(bloc, _list()));
    bloc.add(const GenericListInit());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Could not load. Tap to retry.'));
    await tester.pumpAndSettle();

    expect(find.text('item 0'), findsOneWidget);
  });

  testWidgets('a failed append shows a retry footer', (tester) async {
    final bloc = TestListBloc();
    bloc.add(const GenericListInit());
    await tester.pump();
    bloc.failuresLeft = 1;
    await tester.pumpWidget(_host(bloc, _list()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Could not load more. Tap to retry.'));
    await tester.pumpAndSettle();

    expect(find.text('item 2'), findsOneWidget);
  });

  testWidgets('an empty list says so', (tester) async {
    final bloc = TestListBloc(total: 0);
    await tester.pumpWidget(_host(bloc, _list()));
    bloc.add(const GenericListInit());
    await tester.pumpAndSettle();

    expect(find.text('Nothing here'), findsOneWidget);
  });

  testWidgets('groupBy adds section headers', (tester) async {
    final bloc = TestListBloc(total: 2);
    await tester.pumpWidget(_host(bloc, _list(groupBy: (i) => i.isOdd)));
    bloc.add(const GenericListInit());
    await tester.pumpAndSettle();

    expect(find.text('odd false'), findsOneWidget);
    expect(find.text('odd true'), findsOneWidget);
  });

  testWidgets('the listener reports failures', (tester) async {
    final bloc = TestListBloc()..failuresLeft = 1;
    final failures = <Failure>[];
    await tester.pumpWidget(
      _host(
        bloc,
        AppBlocListener<TestListBloc, _ListState>(
          onError: (context, failure) => failures.add(failure),
          child: const SizedBox(),
        ),
      ),
    );

    bloc.add(const GenericListInit());
    await tester.pumpAndSettle();

    expect(failures, [testFailure]);
  });

  testWidgets('the selector rebuilds only when its value changes', (
    tester,
  ) async {
    final bloc = TestListBloc();
    var builds = 0;
    await tester.pumpWidget(
      _host(
        bloc,
        AppBlocSelector<
          TestListBloc,
          _ListState,
          GenericListReady<int, TestFilter>,
          int
        >(
          selector: (ready) => ready.items?.length ?? 0,
          builder: (context, count) {
            builds++;
            return Text('count $count');
          },
        ),
      ),
    );

    bloc.add(const GenericListInit());
    await tester.pumpAndSettle();
    bloc.add(const GenericListViewChanged());
    bloc.add(const GenericListCancelled());
    await tester.pumpAndSettle();

    expect(find.text('count 2'), findsOneWidget);
    expect(builds, 2);
  });
}
