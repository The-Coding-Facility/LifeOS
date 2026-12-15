import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart';

void main() {
  const g = IngredientUnit.gram;
  const ml = IngredientUnit.milliliter;
  const piece = IngredientUnit.piece;

  test('Menge vorn, hinten, angeklebt, mit Komma und ohne Einheit', () {
    final cases = {
      '2 l Milch': const ShoppingInput('Milch', amount: 2000, unit: ml),
      '0,5 l Sahne': const ShoppingInput('Sahne', amount: 500, unit: ml),
      '1,5 kg Mehl': const ShoppingInput('Mehl', amount: 1500, unit: g),
      '500g Hack': const ShoppingInput('Hack', amount: 500, unit: g),
      'Milch 500 ml': const ShoppingInput('Milch', amount: 500, unit: ml),
      'Hack 500g': const ShoppingInput('Hack', amount: 500, unit: g),
      'Eier 10': const ShoppingInput('Eier', amount: 10, unit: piece),
      '3 Äpfel': const ShoppingInput('Äpfel', amount: 3, unit: piece),
      '2x Brot': const ShoppingInput('Brot', amount: 2, unit: piece),
      '2 x Brot': const ShoppingInput('Brot', amount: 2, unit: piece),
      '4 Stück Brötchen': const ShoppingInput('Brötchen', amount: 4, unit: piece),
      '2 Dosen Tomaten': const ShoppingInput('Dosen Tomaten', amount: 2, unit: piece),
      '  Klopapier  ': const ShoppingInput('Klopapier'),
      'Vitamin B12': const ShoppingInput('Vitamin B12'),
      '7up': const ShoppingInput('7up'),
      '2,5 kg': const ShoppingInput('2,5 kg'),
      '0 Eier': const ShoppingInput('0 Eier'),
    };
    for (final MapEntry(key: text, value: expected) in cases.entries) {
      expect(parseShoppingInput(text), expected, reason: text);
    }
  });

  test('Anzeige: ab 1000 in kg bzw. l, ohne Einheit nur die Zahl', () {
    expect(formatShoppingQuantity(500, g), '500 g');
    expect(formatShoppingQuantity(1500, g), '1,5 kg');
    expect(formatShoppingQuantity(2000, ml), '2 l');
    expect(formatShoppingQuantity(250, ml), '250 ml');
    expect(formatShoppingQuantity(3, piece), '3 Stück');
    expect(formatShoppingQuantity(2, null), '2');
    expect(formatShoppingQuantity(null, g), '');
    expect(ShoppingUnit.display(1500, g), (1.5, ShoppingUnit.kilogram));
  });
}
