enum SoundEvent { preparation, intervalBell, practice }

extension SoundEventKeys on SoundEvent {
  String get preferenceKey => switch (this) {
        SoundEvent.preparation => 'sound_preparation_index',
        SoundEvent.intervalBell => 'sound_interval_bell_index',
        SoundEvent.practice => 'sound_practice_index',
      };

  String get menuTitle => switch (this) {
        SoundEvent.preparation => 'Start sound',
        SoundEvent.intervalBell => 'Interval sound',
        SoundEvent.practice => 'End sound',
      };
}

const soundOptionLabels = <String>[
  'None',
  'Ding 1',
  'Ding 2',
  'Ding 3',
  'Ding 4',
  'Ding-ding-ding',
  'Bell',
  'Double bell',
  'Gong 1',
  'Gong 2',
  'Gong 3',
  'Electro 1',
  'Electro 2',
  'Electro 3',
  'Electro 4',
  'Electro 5',
  'Instrumental 1',
  'Instrumental 2',
  'Instrumental 3',
];

const soundOptionAssets = <String>[
  '',
  'Ding 1.mp3',
  'Ding 2.mp3',
  'Ding 3.mp3',
  'Ding 4.mp3',
  'Ding-ding-ding.mp3',
  'Bell.mp3',
  'Double bell.mp3',
  'Gong 1.mp3',
  'Gong 2.mp3',
  'Gong 3.mp3',
  'Electro 1.mp3',
  'Electro 2.mp3',
  'Electro 3.mp3',
  'Electro 4.mp3',
  'Electro 5.mp3',
  'Instrumental 1.mp3',
  'Instrumental 2.mp3',
  'Instrumental 3.mp3',
];

const defaultSoundSelections = <SoundEvent, int>{
  SoundEvent.preparation: 2,
  SoundEvent.intervalBell: 4,
  SoundEvent.practice: 8,
};

int normalizeSoundIndex(int? value) => value != null &&
        value >= 0 &&
        value < soundOptionLabels.length
    ? value
    : 0;

Map<SoundEvent, int> defaultSoundSelectionMap() => Map.of(defaultSoundSelections);

Map<SoundEvent, int> decodeSoundSelections(Map<String, Object?> values) => {
      for (final event in SoundEvent.values)
        event: normalizeSoundIndex(values[event.preferenceKey] as int?),
    };

Map<String, int> encodeSoundSelections(Map<SoundEvent, int> selections) => {
      for (final event in SoundEvent.values)
        event.preferenceKey: normalizeSoundIndex(selections[event]),
    };

String? soundAssetFor(Map<SoundEvent, int> selections, SoundEvent event) {
  final index = normalizeSoundIndex(selections[event]);
  if (index == 0) return null;
  return soundOptionAssets[index];
}
