import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:verdict/verdict.dart';

import 'app_bloc_state.dart';
import 'generic_list_bloc.dart';

const double _padding = 16;

/// What [GenericListView] and [GenericListSliver] share.
abstract class _GenericList<B extends GenericListBloc<T, F>, T, F>
    extends StatelessWidget {
  const _GenericList({
    required this.itemBuilder,
    this.loadingBuilder,
    this.emptyBuilder,
    this.errorBuilder,
    this.footerLoadingBuilder,
    this.footerErrorBuilder,
    this.endBuilder,
    this.separatorBuilder,
    this.groupBy,
    this.sectionBuilder,
    this.padding,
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

  /// Shown when the first load failed; call `retry` to load again. The reason
  /// is in [GenericListReady.loadFailure].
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

  /// The last row once there are no more pages, or `null` for none.
  final WidgetBuilder? endBuilder;

  /// Builds what goes between two neighbouring items. None is placed next to a
  /// section header or the footer.
  final WidgetBuilder? separatorBuilder;

  /// The section an item belongs to.
  final Object? Function(T item)? groupBy;

  /// Builds the header of the section with [key].
  final Widget Function(BuildContext context, Object? key)? sectionBuilder;

  /// The list's padding.
  final EdgeInsetsGeometry? padding;

  /// Wraps a widget that stands in for the whole list.
  Widget _placeholder(Widget child);

  /// Builds the scrolling rows.
  Widget _list(
    int count,
    IndexedWidgetBuilder builder,
    IndexedWidgetBuilder? separator,
  );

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
      if (!ready.initialLoadFailed) return _placeholder(_loading(context));
      void retry() => bloc.add(GenericListRefreshed<T, F>());
      return _placeholder(
        errorBuilder?.call(context, retry) ??
            _Retry('Could not load. Tap to retry.', retry),
      );
    }
    final footer = _footer(context, ready, bloc);
    if (items.isEmpty && footer == null) {
      // A view or a local removal can empty the loaded rows while the server
      // has more; no row is left to ask for them.
      if (ready.hasMore && !ready.isLoading) {
        bloc.add(GenericListNearEnd<T, F>(remaining: 0));
        return _placeholder(_loading(context));
      }
      return _placeholder(
        emptyBuilder?.call(context) ?? const _Message('Nothing here'),
      );
    }

    final rows = groupBy == null ? null : _rows(ready);
    final length = rows?.length ?? items.length;
    final threshold = bloc.prefetchThreshold;
    final between = separatorBuilder;
    return _list(
      length + (footer == null ? 0 : 1),
      (context, index) {
        if (index == length) return footer!;
        final row = rows?[index];
        if (row != null && row.isHeader) {
          return sectionBuilder!(context, row.sectionKey);
        }
        final remaining = row?.remaining ?? length - index - 1;
        // Only rows near the end, rather than an event per row built.
        if (remaining <= threshold) {
          bloc.add(GenericListNearEnd<T, F>(remaining: remaining));
        }
        return itemBuilder(context, row == null ? items[index] : row.item as T);
      },
      between == null
          ? null
          : (context, index) {
              final beside =
                  index + 1 >= length ||
                  (rows != null &&
                      (rows[index].isHeader || rows[index + 1].isHeader));
              return beside ? const SizedBox.shrink() : between(context);
            },
    );
  }

  Widget _loading(BuildContext context) =>
      loadingBuilder?.call(context) ?? const _Message('Loading…');

  List<_Row<T>> _rows(GenericListReady<T, F> ready) {
    var remaining = ready.visibleItems!.length;
    return [
      for (final section in ready.sectionsBy(groupBy!)!) ...[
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
    if (failure == null) {
      final done = !ready.hasMore && !ready.isLoading;
      return done && (ready.visibleItems?.isNotEmpty ?? false)
          ? endBuilder?.call(context)
          : null;
    }
    void retry() => bloc.add(GenericListLoadMoreRetried<T, F>());
    return footerErrorBuilder?.call(context, failure, retry) ??
        _Retry('Could not load more. Tap to retry.', retry);
  }
}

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
    extends _GenericList<B, T, F> {
  /// Creates a list view.
  const GenericListView({
    required super.itemBuilder,
    super.loadingBuilder,
    super.emptyBuilder,
    super.errorBuilder,
    super.footerLoadingBuilder,
    super.footerErrorBuilder,
    super.endBuilder,
    super.separatorBuilder,
    super.groupBy,
    super.sectionBuilder,
    super.padding,
    this.controller,
    this.physics,
    this.scrollDirection = Axis.vertical,
    this.reverse = false,
    this.shrinkWrap = false,
    super.key,
  });

  /// The list's scroll controller.
  final ScrollController? controller;

  /// The list's scroll physics.
  final ScrollPhysics? physics;

  /// The axis the list scrolls along.
  final Axis scrollDirection;

  /// Whether the list starts at the far end, as a chat does.
  final bool reverse;

  /// Whether the list is only as long as its rows.
  final bool shrinkWrap;

  @override
  Widget _placeholder(Widget child) => child;

  @override
  Widget _list(
    int count,
    IndexedWidgetBuilder builder,
    IndexedWidgetBuilder? separator,
  ) => separator == null
      ? ListView.builder(
          controller: controller,
          padding: padding,
          physics: physics,
          scrollDirection: scrollDirection,
          reverse: reverse,
          shrinkWrap: shrinkWrap,
          itemCount: count,
          itemBuilder: builder,
        )
      : ListView.separated(
          controller: controller,
          padding: padding,
          physics: physics,
          scrollDirection: scrollDirection,
          reverse: reverse,
          shrinkWrap: shrinkWrap,
          itemCount: count,
          itemBuilder: builder,
          separatorBuilder: separator,
        );
}

/// [GenericListView] as a sliver, for a `CustomScrollView` with an app bar or
/// other slivers around the list.
///
/// The loading, empty and error placeholders fill the rest of the viewport.
class GenericListSliver<B extends GenericListBloc<T, F>, T, F>
    extends _GenericList<B, T, F> {
  /// Creates a sliver list.
  const GenericListSliver({
    required super.itemBuilder,
    super.loadingBuilder,
    super.emptyBuilder,
    super.errorBuilder,
    super.footerLoadingBuilder,
    super.footerErrorBuilder,
    super.endBuilder,
    super.separatorBuilder,
    super.groupBy,
    super.sectionBuilder,
    super.padding,
    super.key,
  });

  Widget _padded(Widget sliver) => padding == null
      ? sliver
      : SliverPadding(padding: padding!, sliver: sliver);

  @override
  Widget _placeholder(Widget child) =>
      _padded(SliverFillRemaining(hasScrollBody: false, child: child));

  @override
  Widget _list(
    int count,
    IndexedWidgetBuilder builder,
    IndexedWidgetBuilder? separator,
  ) => _padded(
    separator == null
        ? SliverList.builder(itemCount: count, itemBuilder: builder)
        : SliverList.separated(
            itemCount: count,
            itemBuilder: builder,
            separatorBuilder: separator,
          ),
  );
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
