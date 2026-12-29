import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nudge/core/app_colors.dart';
import 'package:nudge/core/categories.dart';
import 'package:nudge/core/category_colors.dart';
import 'package:nudge/core/category_icons.dart';
import 'package:nudge/core/database.dart';
import 'package:nudge/core/default_categories.dart';
import 'package:nudge/features/categories/category_problems.dart';
import 'package:nudge/features/categories/save_category.dart';
import 'package:nudge/features/categories/search_icons.dart';

import 'contrast.dart';
import 'habit_fixtures.dart';
import 'test_database.dart';

// Every icon name that can be saved on a phone or the server. A new icon is added here, and none is ever renamed or removed.
const _savedIconNames =
    'Medical,Heart,Pulse,Medicine,Syringe,Meditation,Spa,Sleep,Bed,Water,Shower,Clean hands,Face,Mind,Weight,Eye,Stop,No smoking,No alcohol,'
    'Gym,Running,Walking,Cycling,Swimming,Hiking,Gymnastics,Martial arts,Boxing,Cricket,Football,Basketball,Tennis,Volleyball,Hockey,Golf,Skating,Trophy,Timer,'
    'Cutlery,Meal,Coffee,Rice bowl,Noodles,Pizza,Burger,Egg,Fruit,Vegetables,Ice cream,Cake,Cookie,Drink,Cooking,Oven,'
    'Graduation cap,Book,Library,Notes,Pencil,Language,Science,Maths,Idea,Briefcase,Laptop,Code,Email,Phone,Calendar,Tasks,Chart,Target,Tools,Clock,'
    'Dollar,Rupee,Savings,Wallet,Bank,Card,Bill,Shopping,Bag,Growth,Gift,'
    'House,Cleaning,Laundry,Clothes,Sofa,Key,Plant,Garden,Pet,Baby,Family,Recycle,Dustbin,Power,'
    'Mountains,Park,Forest,Beach,Sun,Fire,Car,Motorbike,Bus,Train,Flight,Luggage,Map,World,'
    'Ticket,Brush,Palette,Camera,Music,Piano,Singing,Headphones,Film,TV,Games,Puzzle,Dice,Theatre,Chat,People,Person,Handshake,Volunteer,Party,Mobile,'
    'Shapes,Star,Flag,Bell,Lightning,Smile,Prayer,Mosque,Church,Diamond,Rocket,Lock';

void main() {
  test('every icon has its own name, and each default category has one', () {
    final names = [
      for (final group in categoryIconGroups.values) ...group.keys,
    ];
    expect(names.toSet().length, names.length);
    expect(names, containsAll(defaultCategories.map((entry) => entry.icon)));
    expect(names, unorderedEquals(_savedIconNames.split(',')));
  });

  test('a name is needed and not taken twice, whatever its case', () {
    ItemCategory named(String categoryId, String name) => ItemCategory(
      categoryId: categoryId,
      name: name,
      icon: 'Shapes',
      color: 0,
      createdAt: 0,
      updatedAt: 0,
    );
    final categories = [named('work', 'Work'), named('art', 'Art')];
    String? problem(String name, {String? of}) =>
        categoryNameProblem(name, categories, categoryId: of);
    for (final name in ['', '   ']) {
      expect(problem(name), isNotNull, reason: '"$name"');
    }
    for (final name in ['Work', 'work', ' WORK ']) {
      expect(problem(name), isNotNull, reason: '"$name"');
    }
    expect(problem('Workshop'), isNull);
    // Saving a category under its own name is no second one.
    expect(problem('work', of: 'work'), isNull);
    expect(problem('Art', of: 'work'), isNotNull);
  });

  test('icons are found by their name, group or words, in any case', () {
    List<String> names(String query) => [
      for (final icons in searchIcons(query).values) ...icons,
    ];
    final all = [for (final group in categoryIconGroups.values) ...group.keys];
    expect(names(''), all);
    expect(names(' cRiCkEt '), contains('Cricket'));
    expect(names('bat'), contains('Cricket'));
    final group = categoryIconGroups.keys.first;
    expect(names(group), containsAll(categoryIconGroups[group]!.keys));
    expect(searchIcons('zzz'), isEmpty);
  });

  test('a category color can be read as a tile and as a chip', () {
    // A custom color can be anything, so steps over the whole range are checked too.
    const steps = [0, 51, 102, 153, 204, 255];
    for (final color in [
      ...categoryPalette,
      for (final red in steps)
        for (final green in steps)
          for (final blue in steps) Color.fromARGB(255, red, green, blue),
    ]) {
      expect(
        contrast(onCategoryColor(color), color),
        greaterThanOrEqualTo(3),
        reason: colorHex(color),
      );
    }
    expect(onCategoryColor(Colors.black), Colors.white);
    expect(onCategoryColor(Colors.white), isNot(Colors.white));
    for (final colors in [AppColors.light, AppColors.dark]) {
      for (final color in categoryPalette) {
        final text = colors.readable(color);
        // The icons to choose from.
        expect(
          contrast(text, colors.subtle),
          greaterThanOrEqualTo(3),
          reason: colorHex(color),
        );
        final fill = Color.alphaBlend(
          colors.readableSoft(color),
          colors.surface,
        );
        expect(
          contrast(text, fill),
          greaterThanOrEqualTo(4.5),
          reason: colorHex(color),
        );
      }
    }
  });

  test('a deleted category gives its items to Other', () async {
    final database = memoryDatabase();
    addTearDown(database.close);
    final container = databaseContainer(database);
    container.listen(categoriesProvider, (_, _) {});
    final categories = await container.read(categoriesProvider.future);
    expect(categories.map((category) => category.name), [
      'Quit a bad habit',
      'Art',
      'Meditation',
      'Study',
      'Sports',
      'Entertainment',
      'Social',
      'Finance',
      'Health',
      'Work',
      'Nutrition',
      'Home',
      'Outdoor',
      'Other',
    ]);
    expect(container.read(categoryProvider('health'))?.name, 'Health');
    expect(container.read(categoryProvider('unknown'))?.name, 'Other');

    await database.into(database.actions).insert(habitItem());
    // A deleted item too, as an undo can bring it back.
    await database
        .into(database.actions)
        .insert(
          habitItem().copyWith(actionId: 'gone', deletedAt: const Value(1)),
        );
    await deleteCategory(database, 'health');
    for (final item in await database.select(database.actions).get()) {
      expect(item.categoryId, otherCategoryId, reason: item.actionId);
      expect(item.updatedAt, greaterThan(0), reason: item.actionId);
    }
    await pumpEventQueue();
    expect(
      container
          .read(categoriesProvider)
          .requireValue
          .map((category) => category.categoryId),
      isNot(contains('health')),
    );
  });
}
