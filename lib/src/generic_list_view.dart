import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:verdict/verdict.dart';

import 'app_bloc_state.dart';
import 'generic_list_bloc.dart';

const double _padding = 16;

/// A scrolling list driven by a [GenericListBloc], with the loading, empty,
/// retry and footer states handled.
///
/// Shows [GenericListReady.visibleItems] and asks for the next page as the end
/// approaches. It reads the bloc from the widget tree and dispatches no
/// [GenericListInit]; do that where the bloc is created. Failures are not
/// reported from here: wrap it in an `AppBlocListener` for that.
///
/// The default placeholders are plain text, so the package does not depend on
/// a design library. Pass builders to match your app.
///
/// With [groupBy], each section of [GenericListReady.sectionsBy] is preceded by
/// [sectionBuilder]'s header.
class GenericListView<B extends GenericListBloc<T, F>, T, F>
    extends StatelessWidget {
  /// Creates a list view.
  const GenericListView({
    required this.itemBuilder,
    this.loadingBuilder,
    this.emptyBuilder,
    this.errorBuilder,
    this.footerLoadingBuilder,
    this.footerErrorBuilder,
    this.groupBy,
    this.sectionBuilder,
    this.controller,
    this.padding,
    this.physics,
    super.key,
  }) : assert(
         (groupBy == null) == (sectionBuilder == null),
         'groupBy and sectionBuilder go together',
       );

  /// Builds the row for [item].
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// Shown while the first page loads.
  final WidgetBuilder? loadingBuilder;

  /// Shown when there is nothing to list.
  final WidgetBuilder? emptyBuilder;

  /// Shown when the first load failed; call `retry` to load again.
  final Widget Function(BuildContext context, VoidCallback retry)? errorBuilder;

  /// The last row while a page is being appended.
  final WidgetBuilder? footerLoadingBuilder;

  /// The last row after an append failed; call `retry` to try again.
  final Widget Function(
    BuildContext context,
    Failure failure,
    VoidCallback retry,
  )?
  footerErrorBuilder;

  /// The section an item belongs to.
  final Object? Function(T item)? groupBy;

  /// Builds the header of the section with [key].
  final Widget Function(BuildContext context, Object? key)? sectionBuilder;

  /// The list's scroll controller.
  final ScrollController? controller;

  /// The list's padding.
  final EdgeInsetsGeometry? padding;

  /// The list's scroll physics.
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<B, AppBlocState<GenericListReady<T, F>>>(
        buildWhen: (_, current) => current.kind == AppBlocStateKind.ready,
        builder: (context, state) => _buildReady(context, state.ready),
      );

  Widget _buildReady(BuildContext context, GenericListReady<T, F> ready) {
    final bloc = context.read<B>();
    final items = ready.visibleItems;
    if (items == null) {
      if (!ready.initialLoadFailed) {
        return loadingBuilder?.call(context) ?? const _Message('Loading…');
      }
      void retry() => bloc.add(GenericListRefreshed<T, F>());
      return errorBuilder?.call(context, retry) ??
          _Retry('Could not load. Tap to retry.', retry);
    }
    final footer = _footer(context, ready, bloc);
    if (items.isEmpty && footer == null) {
      return emptyBuilder?.call(context) ?? const _Message('Nothing here');
    }

    final rows = _rows(ready, items);
    return ListView.builder(
      controller: controller,
      padding: padding,
      physics: physics,
      itemCount: rows.length + (footer == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == rows.length) return footer!;
        final row = rows[index];
        if (row.isHeader) return sectionBuilder!(context, row.sectionKey);
        bloc.add(GenericListNearEnd<T, F>(remaining: row.remaining));
        return itemBuilder(context, row.item as T);
      },
    );
  }

  List<_Row<T>> _rows(GenericListReady<T, F> ready, List<T> items) {
    final sections = groupBy == null ? null : ready.sectionsBy(groupBy!);
    if (sections == null) {
      return [
        for (final (index, item) in items.indexed)
          _Row.item(item, items.length - index - 1),
      ];
    }
    var remaining = items.length;
    return [
      for (final section in sections) ...[
        _Row.header(section.key),
        for (final item in section.items) _Row.item(item, --remaining),
      ],
    ];
  }

  Widget? _footer(BuildContext context, GenericListReady<T, F> ready, B bloc) {
    if (ready.isLoadingMore) {
      return footerLoadingBuilder?.call(context) ??
          const _Message('Loading more…');
    }
    final failure = ready.loadMoreFailure;
    if (failure == null) return null;
    void retry() => bloc.add(GenericListLoadMoreRetried<T, F>());
    return footerErrorBuilder?.call(context, failure, retry) ??
        _Retry('Could not load more. Tap to retry.', retry);
  }
}

/// A section header, or an item with the number of items below it.
class _Row<T> {
  const _Row.header(this.sectionKey)
    : isHeader = true,
      item = null,
      remaining = 0;

  const _Row.item(T this.item, this.remaining)
    : isHeader = false,
      sectionKey = null;

  final bool isHeader;
  final Object? sectionKey;
  final T? item;
  final int remaining;
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(padding: const EdgeInsets.all(_padding), child: Text(text)),
  );
}

class _Retry extends StatelessWidget {
  const _Retry(this.text, this.onRetry);

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: FocusableActionDetector(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onRetry();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onRetry,
        child: _Message(text),
      ),
    ),
  );
}
