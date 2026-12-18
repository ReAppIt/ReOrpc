import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:re_orpc/src/standard_server/event_stream/meta.dart';
import 'package:re_orpc/src/standard_server/event_stream/types.dart';

final _lineEndingRegex = RegExp(r'\r\n?|\n');
final _messageDelimiterRegex = RegExp(r'[\r\n]{3,}|\r\r|\n[\r\n]');
final _leadingLineEndingsRegex = RegExp(r'^[\r\n]+');
final _asciiDigitsRegex = RegExp(r'^[0-9]+$');

const _maxDelimiterOverlap = 2;
const _space = 0x20;
const _lf = 0x0a;
const _cr = 0x0d;

/// Decodes a single Server-Sent Events message frame into an [EventStreamMessage].
EventStreamMessage decodeEventStreamMessage(String encoded) {
  String? event;
  String? data;
  String? id;
  int? retry;
  List<String>? comments;

  for (final line in encoded.split(_lineEndingRegex)) {
    if (line.isEmpty) {
      continue;
    }

    final index = line.indexOf(':');
    final String value;
    if (index == -1) {
      value = '';
    } else if (index + 1 < line.length &&
        line.codeUnitAt(index + 1) == _space) {
      value = line.substring(index + 2);
    } else {
      value = line.substring(index + 1);
    }

    if (index == 0) {
      (comments ??= <String>[]).add(value);
      continue;
    }

    final field = index == -1 ? line : line.substring(0, index);
    switch (field) {
      case 'data':
        data = data == null ? value : '$data\n$value';
      case 'event':
        event = value;
      case 'id':
        if (isEventStreamMessageId(value)) {
          id = value;
        }
      case 'retry':
        if (_asciiDigitsRegex.hasMatch(value)) {
          final parsed = int.tryParse(value, radix: 10);
          if (parsed != null && isEventStreamMessageRetry(parsed)) {
            retry = parsed;
          }
        }
    }
  }

  if (event == null || event.isEmpty) {
    event = data == null ? null : 'message';
  }

  return EventStreamMessage(
    event: event,
    data: data,
    id: id,
    retry: retry,
    comments: comments,
  );
}

/// Incremental Server-Sent Events decoder that emits each complete message to [_onEvent].
final class EventStreamDecoder {
  /// Creates a decoder that invokes [_onEvent] for each complete message.
  EventStreamDecoder(this._onEvent);

  final void Function(EventStreamMessage event) _onEvent;
  final List<String> _pending = <String>[];
  String _tail = '';

  /// Feeds the next decoded UTF-8 [chunk] and emits any complete messages found.
  void feed(String chunk) {
    if (_pending.isEmpty && chunk.isNotEmpty) {
      final first = chunk.codeUnitAt(0);
      if (first == _lf || first == _cr) {
        chunk = chunk.replaceFirst(_leadingLineEndingsRegex, '');
      }
    }

    if (chunk.isEmpty) {
      return;
    }

    final scan = '$_tail$chunk';
    _pending.add(chunk);

    final matches = _messageDelimiterRegex.allMatches(scan).toList();
    if (matches.isEmpty) {
      _tail = scan.length <= _maxDelimiterOverlap
          ? scan
          : scan.substring(scan.length - _maxDelimiterOverlap);
      return;
    }

    final buffered = _pending.length == 1 ? chunk : _pending.join();
    final offset = buffered.length - scan.length;
    final parts = <String>[];
    var start = 0;

    for (final match in matches) {
      parts.add(buffered.substring(start, offset + match.start));
      start = offset + match.end;
    }

    final incomplete = buffered.substring(start);
    _pending.clear();
    if (incomplete.isNotEmpty) {
      _pending.add(incomplete);
    }
    _tail = incomplete.length <= _maxDelimiterOverlap
        ? incomplete
        : incomplete.substring(incomplete.length - _maxDelimiterOverlap);

    for (final encoded in parts) {
      _onEvent(decodeEventStreamMessage(encoded));
    }
  }

  /// Finishes decoding; throws [EventStreamDecoderError] if a partial message remains.
  void end() {
    if (_pending.isNotEmpty) {
      throw const EventStreamDecoderError('Event Stream ended before complete');
    }
  }
}
