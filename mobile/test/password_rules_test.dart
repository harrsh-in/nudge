import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/features/account/account_problems.dart';
import 'package:nudge/features/account/password_level.dart';
import 'package:nudge/features/account/password_rules.dart';

void main() {
  test('the app and the API have the same password pattern', () {
    expect(
      File('../api/src/modules/auth/password.ts').readAsStringSync(),
      contains('/${passwordPattern.pattern}/u;'),
    );
  });

  test('every symbol on the screen counts, and no other character', () {
    for (final symbol in passwordSymbols.split('')) {
      expect(passwordPattern.hasMatch('Abcdef1$symbol'), isTrue);
    }
    for (final other in ['~', '€', ' ', 'x', '2']) {
      expect(passwordPattern.hasMatch('Abcdef1$other'), isFalse);
    }
  });

  test('a password has 8 to 128 characters', () {
    String ofLength(int length) => 'Aa1!'.padRight(length, 'x');
    for (final (length, isValid) in [
      (7, false),
      (8, true),
      (128, true),
      (129, false),
    ]) {
      expect(
        passwordPattern.hasMatch(ofLength(length)),
        isValid,
        reason: '$length',
      );
    }
  });

  test('each of the four kinds of character is needed', () {
    for (final password in ['ABCDEF1!', 'abcdef1!', 'Abcdefg!', 'Abcdefg1']) {
      expect(passwordPattern.hasMatch(password), isFalse, reason: password);
    }
    expect(passwordPattern.hasMatch('Abcdef1!'), isTrue);
    // Other characters are allowed beside them.
    expect(passwordPattern.hasMatch('Abcdef1! é€~'), isTrue);
  });

  test('a field says what is wrong with it', () {
    for (final (problem, isValid) in [
      (nameProblem(''), false),
      (nameProblem('A'), true),
      (emailProblem(''), false),
      (emailProblem('asha'), false),
      (emailProblem('asha@example'), false),
      (emailProblem('a b@example.com'), false),
      (emailProblem('asha@example.com'), true),
      (newEmailProblem('a@b.co', current: 'a@b.co'), false),
      (newEmailProblem('c@b.co', current: 'a@b.co'), true),
      (codeProblem('12345'), false),
      (codeProblem('123456'), true),
      (backupCodeProblem(''), false),
      (repeatProblem('one', first: 'two'), false),
      (repeatProblem('one', first: 'one'), true),
      (passwordProblem(''), false),
      (passwordProblem('Abcdef1!'), true),
    ]) {
      expect(problem == null, isValid, reason: problem ?? 'no problem');
    }
  });

  test('strength is very strong only from 15 characters', () {
    expect(PasswordLevel.of('Abcdefghijk1!'), PasswordLevel.strong);
    expect(PasswordLevel.of('Abcdefghijkl1!'), PasswordLevel.strong);
    expect(PasswordLevel.of('Abcdefghijklm1!'), PasswordLevel.veryStrong);
    // Length alone is not enough.
    expect(PasswordLevel.of('a' * 20), PasswordLevel.weak);
  });

  for (final (password, level) in [
    ('', PasswordLevel.empty),
    ('abc', PasswordLevel.weak),
    ('abcdefgh', PasswordLevel.weak),
    ('abcdefg1', PasswordLevel.fair),
    ('Abcdefg1', PasswordLevel.medium),
    ('Abcdef1!', PasswordLevel.strong),
    ('Abcdefghijklm1!', PasswordLevel.veryStrong),
  ]) {
    test('"$password" is ${level.name}', () {
      expect(PasswordLevel.of(password), level);
    });
  }
}
