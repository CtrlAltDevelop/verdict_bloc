import 'package:equatable/equatable.dart';

/// A run of list items sharing a [key], from
/// `GenericListReady.sectionsBy`.
final class GenericListSection<K, T> extends Equatable {
  /// Creates a section of [items] under [key].
  const GenericListSection({required this.key, required this.items});

  /// What the items have in common.
  final K key;

  /// The items, in the order they appear in the list.
  final List<T> items;

  @override
  List<Object?> get props => [key, items];
}
