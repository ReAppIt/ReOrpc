/// The comment lines the generated part starts with.
String header(String specPath) =>
    '// coverage:ignore-file\n'
    '// ignore_for_file: type=lint\n'
    '// generated_from: $specPath\n';

/// Formats a single-line schema description as safe doc comment lines.
String formatDocComment(String description, {String indent = ''}) {
  final lines = description
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .take(3);
  return [
    for (final line in lines)
      '$indent/// ${line.replaceAll('[', r'\[').replaceAll(']', r'\]')}',
  ].join('\n');
}
