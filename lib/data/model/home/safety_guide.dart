class GuidePhase {
  const GuidePhase({required this.label, required this.steps});
  final String label;
  final List<String> steps;
}

class SafetyGuideContent {
  const SafetyGuideContent({
    required this.disasterType,
    required this.phases,
    required this.iconAsset,
  });

  final String disasterType;
  final List<GuidePhase> phases;
  final String iconAsset;
}
