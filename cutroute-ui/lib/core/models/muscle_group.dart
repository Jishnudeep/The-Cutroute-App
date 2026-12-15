enum MuscleGroup {
  chest('chest', 'Chest'),
  back('back', 'Back'),
  lats('lats', 'Lats'),
  traps('traps', 'Traps'),
  shoulders('shoulders', 'Shoulders'),
  rearDelts('rear_delts', 'Rear delts'),
  lowerBack('lower_back', 'Lower back'),
  glutes('glutes', 'Glutes'),
  quads('quads', 'Quads'),
  hamstrings('hamstrings', 'Hamstrings'),
  biceps('biceps', 'Biceps'),
  triceps('triceps', 'Triceps'),
  forearms('forearms', 'Forearms'),
  abs('abs', 'Abs'),
  obliques('obliques', 'Obliques'),
  calves('calves', 'Calves');

  final String key;
  final String label;

  const MuscleGroup(this.key, this.label);

  static MuscleGroup fromKey(String key) {
    for (final group in MuscleGroup.values) {
      if (group.key == key) return group;
    }
    throw FormatException('Unknown muscle group key: $key');
  }
}
