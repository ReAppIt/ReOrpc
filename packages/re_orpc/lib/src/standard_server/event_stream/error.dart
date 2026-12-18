/// Thrown when event metadata fails validation.
final class EventStreamEncoderError implements Exception {
  /// Creates an encoder error with [message].
  const EventStreamEncoderError(this.message);

  /// Description of the invalid metadata.
  final String message;

  @override
  String toString() => 'EventStreamEncoderError: $message';
}

/// Thrown when an event stream ends with an incomplete message.
final class EventStreamDecoderError implements Exception {
  /// Creates a decoder error with [message].
  const EventStreamDecoderError(this.message);

  /// Description of the decoding failure.
  final String message;

  @override
  String toString() => 'EventStreamDecoderError: $message';
}

/// Exception representing an `event: error` message from an event stream.
final class EventStreamErrorEvent implements Exception {
  /// Creates an error event carrying [data] with an optional [message] and [cause].
  EventStreamErrorEvent(this.data, {String? message, this.cause})
    : message = message ?? 'Error Event';

  /// Decoded payload carried by the error event.
  final Object? data;

  /// Error description, defaulting to `'Error Event'`.
  final String message;

  /// Underlying cause, if any.
  final Object? cause;

  @override
  String toString() => 'EventStreamErrorEvent: $message';
}
