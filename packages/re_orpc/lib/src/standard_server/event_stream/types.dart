import 'package:collection/collection.dart';

/// Metadata attached to a decoded event stream value.
final class EventMeta {
  /// Creates event metadata with optional [id], [retry] delay in ms, and [comments].
  const EventMeta({this.id, this.retry, this.comments});

  /// Event identifier sent back as `last-event-id` on reconnect.
  final String? id;

  /// Reconnection delay in milliseconds advertised by the server.
  final int? retry;

  /// Comment lines associated with the event.
  final List<String>? comments;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EventMeta &&
          id == other.id &&
          retry == other.retry &&
          const ListEquality<String>().equals(comments, other.comments);

  @override
  int get hashCode => Object.hash(
    id,
    retry,
    comments == null ? null : const ListEquality<String>().hash(comments),
  );

  @override
  String toString() => 'EventMeta(id: $id, retry: $retry, comments: $comments)';
}

/// A decoded Server-Sent Events message.
final class EventStreamMessage {
  /// Creates a decoded event stream message.
  const EventStreamMessage({
    this.event,
    this.data,
    this.id,
    this.retry,
    this.comments,
  });

  /// Event type; defaults to `'message'` when [data] is present and unnamed.
  final String? event;

  /// Event data lines joined by `\n`.
  final String? data;

  /// Event identifier.
  final String? id;

  /// Reconnection delay in milliseconds.
  final int? retry;

  /// Comment lines associated with the message.
  final List<String>? comments;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EventStreamMessage &&
          event == other.event &&
          data == other.data &&
          id == other.id &&
          retry == other.retry &&
          const ListEquality<String>().equals(comments, other.comments);

  @override
  int get hashCode => Object.hash(
    event,
    data,
    id,
    retry,
    comments == null ? null : const ListEquality<String>().hash(comments),
  );

  @override
  String toString() =>
      'EventStreamMessage(event: $event, data: $data, id: $id, retry: $retry, comments: $comments)';
}
