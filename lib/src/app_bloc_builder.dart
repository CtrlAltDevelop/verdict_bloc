import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'app_bloc_state.dart';

/// Builds from the ready data of [B] and reports nothing.
///
/// For a second part of a screen that already has an `AppBlocConsumer` or
/// `AppBlocListener`, where another consumer would show each report twice.
class AppBlocBuilder<B extends StateStreamable<S>, S extends AppBlocState<R>, R>
    extends StatelessWidget {
  /// Creates a builder.
  const AppBlocBuilder({required this.builder, this.bloc, super.key});

  /// Builds the content from the always-available ready data.
  final Widget Function(BuildContext context, R ready) builder;

  /// The bloc to read; the one provided above if `null`.
  final B? bloc;

  @override
  Widget build(BuildContext context) => BlocBuilder<B, S>(
    bloc: bloc,
    buildWhen: (_, current) => current.kind == AppBlocStateKind.ready,
    builder: (context, state) => builder(context, state.ready),
  );
}
