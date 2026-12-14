import 'package:flutter_test/flutter_test.dart';
import 'package:verdict_bloc/verdict_bloc.dart';

import 'support/list_harness.dart';

class _KeyedBloc extends TestListBloc {
  @override
  Object Function(int item)? get itemKey =>
      (i) => i;
}

void main() {
  Future<TestListBloc> loaded() async {
    final bloc = TestListBloc()..add(const GenericListInit());
    await settle();
    return bloc;
  }

  test('starts with nothing selected', () async {
    final bloc = await loaded();
    expect(bloc.ready.selectedItems, isEmpty);
    expect(bloc.ready.isSelecting, isFalse);
  });

  test('toggling selects, then deselects, an item', () async {
    final bloc = await loaded();
    bloc.add(const GenericListSelectionToggled<int, TestFilter>(1));
    await settle();
    expect(bloc.ready.selectedItems, [1]);
    expect(bloc.ready.isSelecting, isTrue);

    bloc.add(const GenericListSelectionToggled<int, TestFilter>(1));
    await settle();
    expect(bloc.ready.selectedItems, isEmpty);
  });

  test('select all takes the visible items; clear empties it', () async {
    final bloc = await loaded();
    bloc
      ..add(GenericListViewChanged<int, TestFilter>(where: (i) => i > 0))
      ..add(const GenericListSelectAll<int, TestFilter>());
    await settle();
    expect(bloc.ready.selectedItems, [1]);

    bloc.add(const GenericListSelectionCleared<int, TestFilter>());
    await settle();
    expect(bloc.ready.selectedItems, isEmpty);
  });

  test('toggles by itemKey when one is set', () async {
    final bloc = _KeyedBloc()..add(const GenericListInit());
    await settle();
    bloc
      ..add(const GenericListSelectionToggled<int, TestFilter>(0))
      ..add(const GenericListSelectionToggled<int, TestFilter>(0));
    await settle();
    expect(bloc.ready.selectedItems, isEmpty);
  });

  test('applying a filter clears the selection', () async {
    final bloc = await loaded();
    bloc.add(const GenericListSelectionToggled<int, TestFilter>(0));
    await settle();
    bloc.add(const GenericListFilterApplied<int, TestFilter>(TestFilter()));
    await settle();
    expect(bloc.ready.selectedItems, isEmpty);
  });
}
