/// A function that returns "now".
///
/// Classes that need the current time take a [Clock] instead of calling
/// `DateTime.now()` directly. The app passes [systemClock]; tests pass a
/// fixed time, so results do not depend on when the test runs (for example
/// "safe to spend" on 31 January vs. 1 February).
typedef Clock = DateTime Function();

/// The real clock.
DateTime systemClock() => DateTime.now();
