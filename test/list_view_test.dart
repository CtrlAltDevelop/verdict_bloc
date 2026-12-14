import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/list_harness.dart';

void main() {
  Future<TestListBloc> loaded() async {
    final bloc = TestListBloc()..add(const GenericListInit());
    await settle();
    return bloc;
  }

  test('visibleItems equals items when no view is set', () async {
    final bloc = await loaded();
    expect(bloc.ready.visibleItems, [0, 1]);
  });

  test('filters and sorts the loaded items without a fetch', () async {
    final bloc = await loaded();
    bloc.add(const GenericListLoadMore());
    await settle();
    bloc.requested.clear();

    bloc.add(
      GenericListViewChanged<int, TestFilter>(
        where: (i) => i.isEven == false || i == 0,
        sortBy: (a, b) => b.compareTo(a),
      ),
    );
    await settle();

    expect(bloc.ready.visibleItems, [3, 1, 0]);
    expect(bloc.ready.items, [0, 1, 2, 3]);
    expect(bloc.requested, isEmpty);
  });

  test('a later items change keeps the view applied', () async {
    final bloc = await loaded();
    bloc
      ..add(GenericListViewChanged<int, TestFilter>(sortBy: (a, b) => b - a))
      ..add(GenericListItemsUpdated<int, TestFilter>((i) => [...i, 9]));
    await settle();
    expect(bloc.ready.visibleItems, [9, 1, 0]);
  });

  test('an empty change clears the view', () async {
    final bloc = await loaded();
    bloc
      ..add(GenericListViewChanged<int, TestFilter>(where: (i) => i > 5))
      ..add(const GenericListViewChanged<int, TestFilter>());
    await settle();
    expect(bloc.ready.visibleItems, [0, 1]);
  });
}
