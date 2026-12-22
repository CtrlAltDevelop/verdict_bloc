import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:verdict/verdict.dart';

import 'app_bloc_feedback.dart';
import 'app_bloc_state.dart';

/// Routes the transient states of [B] to the installed
/// [AppBlocFeedbackDelegate], without building anything.
///
/// For a subtree that renders with its own builders — or a `GenericListView` —
/// but should report like an [AppBlocConsumer]. It works inside a
/// `MultiBlocListener` too. Do not stack it on a consumer of the same bloc, or
/// each report is shown twice.
class AppBlocListener<
  B extends StateStreamable<S>,
  S extends AppBlocState<Object?>
>
    extends BlocListener<B, S> {
  /// Creates a listener; each callback overrides the delegate for one kind.
  AppBlocListener({
    void Function(BuildContext context, Failure failure)? onError,
    void Function(BuildContext context, String message)? onSuccess,
    void Function(BuildContext context, String message)? onWarning,
    void Function(BuildContext context, String message)? onInfo,
    super.bloc,
    super.child,
    super.key,
  }) : super(
         listenWhen: (_, current) => current.kind != AppBlocStateKind.ready,
         listener: (context, state) => reportTransient(
           context,
           state,
           onError: onError,
           onSuccess: onSuccess,
           onWarning: onWarning,
           onInfo: onInfo,
         ),
       );
}

/// Sends a transient [state] to its callback, or else to the delegate.
void reportTransient(
  BuildContext context,
  AppBlocState<Object?> state, {
  void Function(BuildContext context, Failure failure)? onError,
  void Function(BuildContext context, String message)? onSuccess,
  void Function(BuildContext context, String message)? onWarning,
  void Function(BuildContext context, String message)? onInfo,
}) {
  final delegate = AppBlocFeedback.maybeOf(context);
  final message = state.feedbackMessage;

  switch (state.kind) {
    case AppBlocStateKind.error:
      final failure = state.errorFailure;
      if (failure == null) return;
      (onError ?? delegate?.onError)?.call(context, failure);
    case AppBlocStateKind.success:
      if (message == null || message.isEmpty) return;
      (onSuccess ?? delegate?.onSuccess)?.call(context, message);
    case AppBlocStateKind.warning:
      if (message == null || message.isEmpty) return;
      (onWarning ?? delegate?.onWarning)?.call(context, message);
    case AppBlocStateKind.info:
      if (message == null || message.isEmpty) return;
      (onInfo ?? delegate?.onInfo)?.call(context, message);
    case AppBlocStateKind.ready:
      break;
  }
}
