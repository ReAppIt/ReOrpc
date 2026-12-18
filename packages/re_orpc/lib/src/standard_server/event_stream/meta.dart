import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';

final _eventMetaStore = Expando<EventMeta>('standardServerEventMeta');
final _invalidIdCharRegex = RegExp(r'[\r\n\x00]');
final _lineEndingRegex = RegExp(r'\r\n|[\n\r]');

/// Whether [value] is a valid SSE `id` (no CR, LF, or NUL characters).
bool isEventStreamMessageId(String value) =>
    !_invalidIdCharRegex.hasMatch(value);

/// Whether [value] is a valid SSE `retry` delay (non-negative integer).
bool isEventStreamMessageRetry(int value) => value >= 0;

/// Whether [value] is a valid SSE comment (no CR or LF characters).
bool isEventStreamMessageComment(String value) =>
    !_lineEndingRegex.hasMatch(value);

/// Whether [value] can carry attached [EventMeta] via [Expando].
///
/// Strings, numbers, booleans, records, and `null` cannot carry metadata.
bool isEventMetaTarget(Object? value) =>
    value != null &&
    value is! String &&
    value is! num &&
    value is! bool &&
    value is! Record;

/// Validates [meta], attaches it to [value] via [Expando], and returns [value].
///
/// Throws [EventStreamEncoderError] on invalid metadata and [ArgumentError]
/// if [value] is a primitive or record when [meta] is non-empty.
T withEventMeta<T extends Object>(T value, EventMeta meta) {
  final id = meta.id;
  if (id != null && !isEventStreamMessageId(id)) {
    throw const EventStreamEncoderError(
      "Event's id must not contain a carriage return, newline or NULL character",
    );
  }

  final retry = meta.retry;
  if (retry != null && !isEventStreamMessageRetry(retry)) {
    throw const EventStreamEncoderError(
      "Event's retry must be a integer and >= 0",
    );
  }

  final comments = meta.comments;
  if (comments != null) {
    for (final comment in comments) {
      if (!isEventStreamMessageComment(comment)) {
        throw const EventStreamEncoderError(
          "Event's comment must not contain a carriage return or newline character",
        );
      }
    }
  }

  if (id == null && retry == null && comments == null) {
    return value;
  }

  if (!isEventMetaTarget(value)) {
    throw ArgumentError.value(
      value,
      'value',
      'Event metadata cannot be attached to primitives or records',
    );
  }

  _eventMetaStore[value] = EventMeta(
    id: id,
    retry: retry,
    comments: comments == null ? null : List<String>.of(comments),
  );

  return value;
}

/// Returns the [EventMeta] attached to [value], or `null` for primitives or untagged objects.
EventMeta? getEventMeta(Object? value) {
  if (!isEventMetaTarget(value)) {
    return null;
  }

  return _eventMetaStore[value!];
}

/// Returns `(value, getEventMeta(value))`.
(T data, EventMeta? meta) unwrapEvent<T>(T value) {
  return (value, getEventMeta(value));
}
