part of 'generic_list_bloc.dart';

/// One change to the loaded items, replayable.
class _Change<T> {
  const _Change(this.apply);

  final List<T> Function(List<T> items) apply;
}

/// What happened to the list since the oldest unsettled optimistic update, so
/// that a failed one can be undone without losing the changes made after it.
class _Journal<T> {
  List<T> _base = const [];
  List<_Change<T>> _changes = [];
  final Set<_Change<T>> _pending = {};

  /// Whether an optimistic update is still unconfirmed.
  bool get isPending => _pending.isNotEmpty;

  /// Starts tracking an optimistic [change] made to [before].
  _Change<T> begin(List<T> before, List<T> Function(List<T>) apply) {
    if (_pending.isEmpty) {
      _base = before;
      _changes = [];
    }
    final change = _Change(apply);
    _changes = [..._changes, change];
    _pending.add(change);
    return change;
  }

  /// Notes a later change, which a rollback has to replay.
  void record(List<T> Function(List<T>) apply) {
    if (_pending.isNotEmpty) _changes = [..._changes, _Change(apply)];
  }

  /// Settles [change]. For a failed one, returns the items without it, or
  /// `null` when the list has since been replaced and nothing needs undoing.
  List<T>? settle(_Change<T> change, {required bool failed}) {
    if (!_pending.remove(change)) return null;
    if (!failed) return null;
    _changes = [
      for (final other in _changes)
        if (other != change) other,
    ];
    return _changes.fold<List<T>>(_base, (items, next) => next.apply(items));
  }

  /// Forgets everything: the list was replaced by another.
  void clear() {
    _pending.clear();
    _changes = [];
    _base = const [];
  }
}
