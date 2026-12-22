import 'dart:async';

import 'package:verdict_bloc/verdict_bloc.dart';

import 'list_harness.dart';

/// A [TestListBloc] whose fetches can be held back, to overlap them with edits.
class GatedBloc extends TestListBloc {
  GatedBloc({super.total, this.ttl, this.keyed = false});

  final Duration? ttl;
  final bool keyed;
  Completer<void>? gate;

  @override
  Duration? get cacheTtl => ttl;

  @override
  Duration get searchDebounce => Duration.zero;

  @override
  Object Function(int item)? get itemKey => keyed ? (i) => i : null;

  @override
  TestFilter withQuery(TestFilter filter, String query) =>
      TestFilter(skip: query.length);

  @override
  Future<Result<PagedData<int>>> fetchPage(TestFilter filter) async {
    await gate?.future;
    return super.fetchPage(filter);
  }

  /// Adds [event] and waits for it to be processed.
  Future<void> send(GenericListEvent<int, TestFilter> event) {
    add(event);
    return settle();
  }
}
