import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/widgets/person_avatar.dart';
import 'package:voiceledger/widgets/person_dialog.dart';

void main() {
  test('initials', () {
    expect(PersonAvatar.initials('aarav kc'), 'AK');
    expect(PersonAvatar.initials('  Sita  '), 'S');
    expect(PersonAvatar.initials('Ram Bahadur Thapa'), 'RB');
  });

  test('name validator', () {
    expect(PersonDialog.validateName(' '), 'Enter a name');
    expect(PersonDialog.validateName('x' * 41), 'Keep it under 40 characters');
    expect(PersonDialog.validateName('Aarav'), isNull);
  });

  test('phone validator (optional)', () {
    expect(PersonDialog.validatePhone(''), isNull);
    expect(PersonDialog.validatePhone('+977 98-0000-0000'), isNull);
    expect(PersonDialog.validatePhone('call me'), 'Digits only, e.g. 98XXXXXXXX');
    expect(PersonDialog.validatePhone('123'), 'Between 7 and 15 digits');
  });

  test('e-mail validator (optional)', () {
    expect(PersonDialog.validateEmail(''), isNull);
    expect(PersonDialog.validateEmail('aarav@example.com'), isNull);
    expect(
      PersonDialog.validateEmail('aarav@'),
      'That does not look like an e-mail',
    );
  });
}
