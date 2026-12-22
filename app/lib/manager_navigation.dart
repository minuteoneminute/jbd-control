enum ManagerBatterySection {
  information,
  cells,
  settings,
  commands,
  history,
  preferences,
  monitoring,
  reports,
  support;

  String get title => switch (this) {
        information => 'Baterie',
        cells => 'Celule',
        settings => 'Setări baterie',
        commands => 'Comenzi baterie',
        history => 'Istoric baterie',
        preferences => 'Preferințe',
        monitoring => 'Monitorizare',
        reports => 'Rapoarte',
        support => 'Asistență și opțiuni avansate',
      };
}
