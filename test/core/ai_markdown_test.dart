import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/core/utils/ai_markdown.dart';

void main() {
  test('plain strips emphasis, headings and bullets', () {
    expect(
      AiMarkdown.plain(
        '## Stay safe\n- **Move** to *higher* ground\n* Call `999`',
      ),
      'Stay safe\nMove to higher ground\nCall 999',
    );
  });

  test('plain keeps numbered steps and drops stray markers', () {
    expect(
      AiMarkdown.plain('1) Turn off power\n2. Leave **now'),
      '1. Turn off power\n2. Leave now',
    );
  });

  test('plain leaves arithmetic and lone asterisks alone', () {
    expect(AiMarkdown.plain('Water rose 2 * 3 cm'), 'Water rose 2 * 3 cm');
  });
}
