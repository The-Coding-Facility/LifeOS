import 'model.dart';
import 'nutrition.dart';

/// Ein eingetippter Artikel, aufgeteilt in Name und Menge.
class ShoppingInput {
  const ShoppingInput(this.name, {this.amount, this.unit});

  final String name;

  /// In g, ml oder Stück (wie gespeichert).
  final double? amount;
  final IngredientUnit? unit;

  @override
  bool operator ==(Object other) =>
      other is ShoppingInput && other.name == name && other.amount == amount && other.unit == unit;

  @override
  int get hashCode => Object.hash(name, amount, unit);

  @override
  String toString() => 'ShoppingInput($name, $amount ${unit?.key})';
}

/// Einheit, wie man sie eintippt oder im Dialog wählt; gespeichert wird in
/// g, ml oder Stück.
enum ShoppingUnit {
  none('ohne', null, 1),
  gram('g', IngredientUnit.gram, 1),
  kilogram('kg', IngredientUnit.gram, 1000),
  milliliter('ml', IngredientUnit.milliliter, 1),
  liter('l', IngredientUnit.milliliter, 1000),
  piece('Stück', IngredientUnit.piece, 1);

  const ShoppingUnit(this.label, this.base, this.factor);

  final String label;
  final IngredientUnit? base;
  final double factor;

  /// Wie eine gespeicherte Menge angezeigt wird: ab 1000 g bzw. ml in kg
  /// bzw. l.
  static (double?, ShoppingUnit) display(double? amount, IngredientUnit? unit) {
    if (amount == null) return (null, ShoppingUnit.none);
    return switch (unit) {
      IngredientUnit.gram when amount >= 1000 => (amount / 1000, ShoppingUnit.kilogram),
      IngredientUnit.gram => (amount, ShoppingUnit.gram),
      IngredientUnit.milliliter when amount >= 1000 => (amount / 1000, ShoppingUnit.liter),
      IngredientUnit.milliliter => (amount, ShoppingUnit.milliliter),
      IngredientUnit.piece => (amount, ShoppingUnit.piece),
      null => (amount, ShoppingUnit.none),
    };
  }
}

const Map<String, ShoppingUnit> _unitWords = {
  'g': ShoppingUnit.gram,
  'gr': ShoppingUnit.gram,
  'gramm': ShoppingUnit.gram,
  'kg': ShoppingUnit.kilogram,
  'kilo': ShoppingUnit.kilogram,
  'ml': ShoppingUnit.milliliter,
  'l': ShoppingUnit.liter,
  'ltr': ShoppingUnit.liter,
  'liter': ShoppingUnit.liter,
  'stk': ShoppingUnit.piece,
  'st': ShoppingUnit.piece,
  'stück': ShoppingUnit.piece,
  'x': ShoppingUnit.piece,
};

final RegExp _numberWithUnit = RegExp(r'^(\d+(?:[.,]\d+)?)([a-zA-ZäöüÄÖÜß]*)\.?$');

ShoppingUnit? _unitOf(String word) => _unitWords[word.toLowerCase().replaceAll('.', '')];

double? _number(String text) => parseAmount(text);

/// Erkennt Mengen in einer Eingabe wie „2 l Milch“, „Milch 500 g“,
/// „1,5 kg Mehl“, „2x Brot“, „3 Äpfel“ oder „Eier 10“. Eine Zahl ohne
/// bekannte Einheit gilt als Stück. Ohne Zahl bleibt alles der Name.
ShoppingInput parseShoppingInput(String text) {
  final clean = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  final words = clean.split(' ');
  ShoppingInput? make(String number, ShoppingUnit unit, List<String> rest) {
    final value = _number(number);
    final name = rest.join(' ').trim();
    if (value == null || value <= 0 || name.isEmpty || _unitOf(name) != null) return null;
    return ShoppingInput(name, amount: value * unit.factor, unit: unit.base);
  }

  if (words.length >= 2) {
    // Menge vorn: „2 l Milch“, „2l Milch“, „3 Äpfel“.
    if (_numberWithUnit.firstMatch(words.first) case final match?) {
      final glued = match.group(2)!;
      if (glued.isNotEmpty) {
        if (_unitOf(glued) case final unit?) {
          if (make(match.group(1)!, unit, words.sublist(1)) case final result?) return result;
        }
      } else if (words.length >= 3 && _unitOf(words[1]) != null) {
        if (make(match.group(1)!, _unitOf(words[1])!, words.sublist(2)) case final result?) return result;
      } else if (make(match.group(1)!, ShoppingUnit.piece, words.sublist(1)) case final result?) {
        return result;
      }
    }
    // Menge hinten: „Milch 500 g“, „Hack 500g“, „Eier 10“.
    if (words.length >= 3 && _unitOf(words.last) != null && _number(words[words.length - 2]) != null) {
      if (make(words[words.length - 2], _unitOf(words.last)!, words.sublist(0, words.length - 2)) case final result?) {
        return result;
      }
    }
    if (_numberWithUnit.firstMatch(words.last) case final match?) {
      final glued = match.group(2)!;
      final unit = glued.isEmpty ? ShoppingUnit.piece : _unitOf(glued);
      if (unit != null) {
        if (make(match.group(1)!, unit, words.sublist(0, words.length - 1)) case final result?) return result;
      }
    }
  }
  return ShoppingInput(clean);
}

/// Menge für die Einkaufsliste: „500 g“, „1,5 kg“, „2 l“, „3 Stück“ oder „3“.
String formatShoppingQuantity(double? amount, IngredientUnit? unit) {
  final (value, shown) = ShoppingUnit.display(amount, unit);
  if (value == null) return '';
  return shown == ShoppingUnit.none ? formatAmount(value) : '${formatAmount(value)} ${shown.label}';
}
