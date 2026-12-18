import 'package:re_orpc/src/client/adapters/standard/link.dart';
import 'package:re_orpc/src/shared/plugin.dart';

/// Link plugin that transforms [StandardLinkOptions] during link construction.
///
/// `before` and `after` order [init] calls relative to other plugins.
abstract class StandardLinkPlugin implements OrderablePlugin {
  /// Creates a link plugin.
  const StandardLinkPlugin();

  @override
  List<String> get before => const [];

  @override
  List<String> get after => const [];

  /// Returns transformed link options with this plugin's modifications applied.
  StandardLinkOptions init(StandardLinkOptions options) => options;
}

/// Orders and runs a list of [StandardLinkPlugin]s in dependency order.
class CompositeStandardLinkPlugin extends StandardLinkPlugin {
  /// Creates a composite plugin sorted via [sortPlugins].
  CompositeStandardLinkPlugin([List<StandardLinkPlugin> plugins = const []])
    : plugins = sortPlugins(plugins);

  @override
  String get name => '~composite';

  /// Plugins sorted into initialization order.
  final List<StandardLinkPlugin> plugins;

  @override
  StandardLinkOptions init(StandardLinkOptions options) {
    var current = options;
    for (final plugin in plugins) {
      current = plugin.init(current);
    }
    return current;
  }
}
