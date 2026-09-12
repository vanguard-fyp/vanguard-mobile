import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/data/model/voice_room.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_provider.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_state.dart';

class AIVoiceAssistantPage extends StatelessWidget {
  final VoiceRoom room;
  const AIVoiceAssistantPage({super.key, required this.room});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AIAssistantCubit>().state;
    final notifier = context.read<AIAssistantCubit>();
    final theme = Theme.of(context);
    String text;
    switch (state.status) {
      case AIAssistantStatus.listening:
        text = 'Listening...';
        break;
      case AIAssistantStatus.thinking:
        text = 'Thinking...';
        break;
      case AIAssistantStatus.speaking:
        text = 'Speaking...';
        break;
      case AIAssistantStatus.paused:
        text = 'Paused';
        break;
      default:
        text = 'Tap the mic to talk';
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Vanguard AI', style: theme.textTheme.headlineMedium),
        centerTitle: true,
      ),
      body: Column(
        children: [
          const SizedBox(height: 15),
          Text(
            'AI Assistant Active\nRoom: ${room.roomId}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const Spacer(),
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: state.status == AIAssistantStatus.listening
                    ? [Colors.blueAccent, Colors.deepPurple]
                    : [Colors.grey.shade800, Colors.black],
              ),
              boxShadow: [
                if (state.status == AIAssistantStatus.speaking)
                  BoxShadow(
                    color: Colors.blueAccent.withValues(alpha: 0.6),
                    blurRadius: 30,
                  ),
              ],
            ),
            child: const Icon(Icons.smart_toy, size: 60, color: Colors.white),
          ),
          const SizedBox(height: 24),

          Text(
            text,
            style: TextStyle(color: theme.colorScheme.primary, fontSize: 16),
          ),

          const Spacer(),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                iconSize: 32,
                icon: const Icon(Icons.call_end_rounded),
                color: theme.colorScheme.error,
                onPressed: () {
                  notifier.disposeAI();
                  context.go('/home');
                },
              ),
              FloatingActionButton(
                backgroundColor: theme.colorScheme.secondary,
                onPressed: notifier.toggleListening,
                child: state.status == AIAssistantStatus.listening ? const Icon(Icons.mic) : Icon(Icons.mic_off),
              ),
              IconButton(
                iconSize: 32,
                icon: Icon(Icons.pause, color: theme.colorScheme.secondary),
                onPressed: notifier.pauseAI,
              ),
            ],
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
