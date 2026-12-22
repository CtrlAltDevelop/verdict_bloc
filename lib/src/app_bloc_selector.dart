import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'app_bloc_state.dart';

/// Rebuilds only when [selector]'s value, taken from the ready data of [B],
/// changes.
///
/// [R] is the ready type and [T] the selected value, which is compared with
/// `==`. Transient states carry the last ready data, so a report does not
/// rebuild it.
class AppBlocSelector<
  B extends StateStreamable<S>,
  S extends AppBlocState<R>,
  R,
  T
>
    extends StatelessWidget {
  /// Creates a selector.
  const AppBlocSelector({
    required this.selector,
    required this.builder,
    this.bloc,
    super.key,
  });

  /// Picks the value this widget depends on.
  final T Function(R ready) selector;

  /// Builds from the selected value.
  final Widget Function(BuildContext context, T value) builder;

  /// The bloc to read; the one provided above if `null`.
  final B? bloc;

  @override
  Widget build(BuildContext context) => BlocSelector<B, S, T>(
    bloc: bloc,
    selector: (state) => selector(state.ready),
    builder: builder,
  );
}
