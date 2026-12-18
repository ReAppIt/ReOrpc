import 'package:re_orpc/src/standard_server/event_stream/error.dart';
import 'package:test/test.dart';

void main() {
  test('EventStreamErrorEvent defaults message and preserves fields', () {
    final errorEvent = EventStreamErrorEvent('data', cause: 'cause');

    expect(errorEvent.message, 'Error Event');
    expect(errorEvent.cause, 'cause');
    expect(errorEvent.data, 'data');

    final custom = EventStreamErrorEvent('data', message: 'custom message');
    expect(custom.message, 'custom message');
  });
}
