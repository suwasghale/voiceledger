import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/routes.dart';
import 'package:voiceledger/screens/not_found_screen.dart';

/// Named routes never crash: an unknown name or wrong arguments show the
/// "Page not found" screen instead.
void main() {
  Widget pageFor(String name, Object? arguments) {
    final Route<dynamic> route = AppRouter.onGenerateRoute(
      RouteSettings(name: name, arguments: arguments),
    );
    expect(route, isA<MaterialPageRoute<dynamic>>());
    // The builder needs a context only for theme lookups; none are made.
    return (route as MaterialPageRoute<dynamic>).builder(_FakeContext());
  }

  for (final String name in <String>[
    Routes.editExpense,
    Routes.expenseDetail,
    Routes.history,
    Routes.personDetail,
  ]) {
    test('$name with the wrong argument → NotFoundScreen', () {
      expect(pageFor(name, 'not the right type'), isA<NotFoundScreen>());
    });
  }

  test('an unknown route name → NotFoundScreen', () {
    expect(pageFor('/does-not-exist', null), isA<NotFoundScreen>());
  });

  test('routes keep their name (for analytics and debugging)', () {
    final Route<dynamic> route = AppRouter.onGenerateRoute(
      const RouteSettings(name: Routes.sync),
    );
    expect(route.settings.name, Routes.sync);
  });
}

class _FakeContext extends Fake implements BuildContext {}
