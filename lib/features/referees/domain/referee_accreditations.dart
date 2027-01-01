class RefereeAccreditations {
  const RefereeAccreditations._();

  static const _levels = ['municipal', 'departamental', 'nacional'];
  static const _labels = {
    'municipal': 'Municipal (básico)',
    'departamental': 'Departamental (intermedio)',
    'nacional': 'Nacional (alto)',
  };

  static List<String> fromHighestLevel(String? value) {
    final level = value?.trim().toLowerCase() ?? '';
    final index = _levels.indexOf(level);
    if (index >= 0) {
      return _levels.take(index + 1).map(label).toList();
    }
    return level.isEmpty ? const [] : [value!.trim()];
  }

  static String label(String value) => _labels[value] ?? value;
}
