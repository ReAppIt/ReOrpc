/// JavaScript's `undefined`, which Dart's `null` cannot tell from `null`.
enum Undefined {
  /// The only value.
  instance,
}

/// JavaScript's `undefined`: no input, or a property to leave out.
const undefined = Undefined.instance;
