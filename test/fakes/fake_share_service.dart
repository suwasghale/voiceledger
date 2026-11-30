import 'package:voiceledger/services/share_service.dart';

/// Records what would have been shared instead of opening a share sheet.
class FakeShareService implements ShareService {
  /// Every text "shared" so far.
  final List<String> shared = <String>[];

  @override
  Future<void> shareText(String text, {String? subject}) async =>
      shared.add(text);
}
