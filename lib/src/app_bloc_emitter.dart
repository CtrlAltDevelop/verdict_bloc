import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:verdict/verdict.dart';

import 'app_bloc_state.dart';

/// Reports from an event handler in one call: emits the [AppBlocMessage], then
/// settles on the given state.
///
/// ```dart
/// case Err(:final failure):
///   emit.reportError(state.ready, failure);
/// ```
///
/// The bloc's state type must be `AppBlocState<R>` itself, as for any
/// [AppBlocMessage]. With a narrower one, such as `Bloc<E, R>`, this compiles
/// but throws a [TypeError].
extension AppBlocReporting<R> on Emitter<AppBlocState<R>> {
  /// Reports [failure] and settles on [settled].
  void reportError(AppBlocState<R> settled, Failure failure) =>
      _report(settled, MessageType.error, failure: failure);

  /// Reports a success and settles on [settled].
  void reportSuccess(
    AppBlocState<R> settled,
    String message, {
    String? title,
  }) => _report(settled, MessageType.success, message: message, title: title);

  /// Reports a caution and settles on [settled].
  void reportWarning(
    AppBlocState<R> settled,
    String message, {
    String? title,
  }) => _report(settled, MessageType.warning, message: message, title: title);

  /// Reports information and settles on [settled].
  void reportInfo(AppBlocState<R> settled, String message, {String? title}) =>
      _report(settled, MessageType.info, message: message, title: title);

  void _report(
    AppBlocState<R> settled,
    MessageType type, {
    Failure? failure,
    String? message,
    String? title,
  }) {
    call(
      AppBlocMessage<R>(
        previous: settled.ready,
        type: type,
        failure: failure,
        description: message,
        title: title,
      ),
    );
    call(settled);
  }
}
