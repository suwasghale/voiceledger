import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:voiceledger/data/settings_store.dart';

/// Tests the real SharedPreferences wrapper, with the plugin's own
/// in-memory platform instead of the phone's storage.
void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('saves and reads strings, ints and bools; remove deletes', () async {
    final SharedPreferencesStore store = await SharedPreferencesStore.create(
      <String>{'a', 'b', 'c'},
    );
    await store.setString('a', 'dark');
    await store.setInt('b', 42);
    await store.setBool('c', true);
    expect(store.getString('a'), 'dark');
    expect(store.getInt('b'), 42);
    expect(store.getBool('c'), isTrue);

    await store.remove('a');
    expect(store.getString('a'), isNull);

    // A second store (= app restart) reads what was saved.
    final SharedPreferencesStore again = await SharedPreferencesStore.create(
      <String>{'a', 'b', 'c'},
    );
    expect(again.getInt('b'), 42);
  });
}
