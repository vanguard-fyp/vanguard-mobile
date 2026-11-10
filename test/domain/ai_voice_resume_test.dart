import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_provider.dart';

void main() {
  const reply = 'Move to higher ground now. Bring your ID and medicine. '
      'Call 999 if water reaches your knees.';

  test('resumes from the start of the sentence it stopped in', () {
    final mid = reply.indexOf('ID');
    expect(AIAssistantCubit.resumeFrom(reply, mid),
        'Bring your ID and medicine. Call 999 if water reaches your knees.');
  });

  test('stopping in the last sentence resumes that sentence', () {
    expect(AIAssistantCubit.resumeFrom(reply, reply.indexOf('knees')),
        'Call 999 if water reaches your knees.');
  });

  test('no progress yet reads the whole reply', () {
    expect(AIAssistantCubit.resumeFrom(reply, 0), reply);
    expect(AIAssistantCubit.resumeFrom(reply, reply.length + 5), reply);
  });

  test('single sentence restarts from the beginning', () {
    const one = 'Stay indoors and away from windows';
    expect(AIAssistantCubit.resumeFrom(one, 12), one);
  });
}
