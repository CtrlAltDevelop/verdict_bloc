part of 'generic_list_bloc.dart';

/// Common list operations, as methods on any [GenericListBloc].
///
/// The edits are [GenericListItemsUpdated] events, so they are ignored before
/// anything has loaded. Items are matched by [GenericListBloc.itemKey] when
/// set, otherwise by equality.
extension GenericListActions<T, F> on GenericListBloc<T, F> {
  /// Whether [item] is selected, without scanning
  /// [GenericListReady.selectedItems].
  bool isSelected(T item) => _selected.containsKey(_selectionKey(item));

  /// Refreshes, and completes once the refresh is over, whether it succeeded,
  /// failed or was superseded. Made for `RefreshIndicator.onRefresh`.
  Future<void> refreshAndWait() async {
    if (isClosed) return;
    final running = state.ready.isRefreshing;
    final states = running
        ? stream
        : stream.skipWhile((s) => !s.ready.isRefreshing);
    // Subscribe before adding, so that no state is missed.
    final done = states.firstWhere(
      (s) => !s.ready.isRefreshing,
      orElse: () => state,
    );
    if (!running) add(GenericListRefreshed<T, F>());
    await done;
  }

  /// Replaces each loaded item matching [test] with `update(item)`.
  void updateWhere(bool Function(T item) test, T Function(T item) update) =>
      add(
        GenericListItemsUpdated<T, F>(
          (items) => items.any(test)
              ? [for (final item in items) test(item) ? update(item) : item]
              : items,
        ),
      );

  /// Removes every loaded item matching [test].
  void removeWhere(bool Function(T item) test) => add(
    GenericListItemsUpdated<T, F>(
      (items) => items.any(test)
          ? [
              for (final item in items)
                if (!test(item)) item,
            ]
          : items,
    ),
  );

  /// Removes [item].
  void removeItem(T item) {
    final key = _selectionKey(item);
    removeWhere((other) => _selectionKey(other) == key);
  }

  /// Replaces the loaded item matching [item], or inserts [item] at [index]
  /// (clamped to the list) if none does.
  void upsertItem(T item, {int index = 0}) {
    final key = _selectionKey(item);
    add(
      GenericListItemsUpdated<T, F>((items) {
        final at = items.indexWhere((other) => _selectionKey(other) == key);
        return at < 0
            ? ([...items]..insert(index.clamp(0, items.length), item))
            : ([...items]..[at] = item);
      }),
    );
  }

  /// Removes the selected items at once, then runs [commit] with them. If it
  /// fails they come back, still selected, and the failure is reported.
  ///
  /// Does nothing when nothing is selected. Items already being removed are not
  /// sent again, so a double tap does not delete twice.
  void removeSelected(Future<Result<Object?>> Function(List<T> items) commit) {
    final items = [
      for (final item in state.ready.selectedItems)
        if (!_removing.contains(_selectionKey(item))) item,
    ];
    if (items.isEmpty) return;
    final keys = {for (final item in items) _selectionKey(item)};
    _removing.addAll(keys);
    add(
      GenericListOptimisticUpdate<T, F>(
        (loaded) => [
          for (final item in loaded)
            if (!keys.contains(_selectionKey(item))) item,
        ],
        () async {
          try {
            final result = await commit(items);
            // Including any a refresh left outside the loaded rows.
            if (result is Ok) {
              _selected = {
                for (final MapEntry(:key, :value) in _selected.entries)
                  if (!keys.contains(key)) key: value,
              };
            }
            return result;
          } finally {
            _removing.removeAll(keys);
          }
        },
      ),
    );
  }
}
