import 'dart:async';

import 'package:verdict_bloc/verdict_bloc.dart';

class TestFilter {
  const TestFilter({this.skip = 0, this.take = 0});

  final int skip;
  final int take;

  @override
  bool operator ==(Object other) =>
      other is TestFilter && other.skip == skip && other.take == take;

  @override
  int get hashCode => Object.hash(skip, take);
}

const testFailure = NetworkFailure(title: 'x', message: 'offline');

/// A list of the ints `0 ..< total`, served [pageSize] at a time.
class TestListBloc extends GenericListBloc<int, TestFilter> {
  TestListBloc({this.total = 6});

  final int total;
  final List<TestFilter> requested = [];

  /// The next this-many fetches fail.
  int failuresLeft = 0;

  @override
  int get pageSize => 2;

  @override
  TestFilter get defaultFilter => const TestFilter();

  @override
  TestFilter withPaging(
    TestFilter filter, {
    required int skip,
    required int take,
  }) => TestFilter(skip: skip, take: take);

  @override
  Future<Result<PagedData<int>>> fetchPage(TestFilter filter) async {
    requested.add(filter);
    if (failuresLeft > 0) {
      failuresLeft--;
      return const Err(testFailure);
    }
    final end = (filter.skip + filter.take).clamp(0, total);
    return Ok(
      PagedData(
        data: [for (var i = filter.skip; i < end; i++) i],
        totalCount: total,
      ),
    );
  }

  GenericListReady<int, TestFilter> get ready => state.ready;
}

Future<void> settle() =>
    Future<void>.delayed(const Duration(milliseconds: 40));
