/// A plugin ordered relative to others by [name].
///
/// [before] and [after] order plugin initialization; unknown names are ignored.
abstract interface class OrderablePlugin {
  /// Identifier referenced by other plugins in [before] and [after].
  String get name;

  /// Names of plugins to initialize after this one.
  List<String> get before;

  /// Names of plugins to initialize before this one.
  List<String> get after;
}

/// Sorts [plugins] into initialization order according to [OrderablePlugin.before]
/// and [OrderablePlugin.after], preserving input order when unconstrained.
///
/// Throws a [StateError] naming a cyclic plugin if a circular dependency exists.
List<T> sortPlugins<T extends OrderablePlugin>(List<T> plugins) {
  final pluginCount = plugins.length;
  final pluginIdToIndices = <String, List<int>>{};

  for (var i = 0; i < pluginCount; i++) {
    final plugin = plugins[i];
    (pluginIdToIndices[plugin.name] ??= <int>[]).add(i);
  }

  final dependencies = List<List<int>>.generate(pluginCount, (_) => <int>[]);

  for (var i = 0; i < pluginCount; i++) {
    final plugin = plugins[i];

    for (final beforeId in plugin.before) {
      final beforeIndices = pluginIdToIndices[beforeId];
      if (beforeIndices != null) {
        for (final beforeIndex in beforeIndices) {
          dependencies[beforeIndex].add(i);
        }
      }
    }

    for (final afterId in plugin.after) {
      final afterIndices = pluginIdToIndices[afterId];
      if (afterIndices != null) {
        for (final afterIndex in afterIndices) {
          dependencies[i].add(afterIndex);
        }
      }
    }
  }

  final sorted = <T>[];
  final placed = <int>{};

  while (sorted.length < pluginCount) {
    var next = -1;
    for (var i = 0; i < pluginCount; i++) {
      if (!placed.contains(i) && dependencies[i].every(placed.contains)) {
        next = i;
        break;
      }
    }

    if (next == -1) {
      final cyclic = _findCyclicPlugin(plugins, dependencies, placed);
      throw StateError(
        'Circular dependency detected involving plugin "${cyclic.name}"',
      );
    }

    placed.add(next);
    sorted.add(plugins[next]);
  }

  return sorted;
}

T _findCyclicPlugin<T extends OrderablePlugin>(
  List<T> plugins,
  List<List<int>> dependencies,
  Set<int> placed,
) {
  final seen = <int>{};
  var current = 0;
  while (placed.contains(current)) {
    current++;
  }

  while (!seen.contains(current)) {
    seen.add(current);
    current = dependencies[current].firstWhere(
      (dependency) => !placed.contains(dependency),
    );
  }

  return plugins[current];
}
