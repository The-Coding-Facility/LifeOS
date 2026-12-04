import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model.dart';
import '../providers.dart';
import '../sport_math.dart';

/// Dashboard-Kachel: heutige Aufnahme als Ringe. Klein: Kalorien. Breit:
/// Kalorien, Wasser, Wasser-Knopf und letztes Training.
class SportTile extends ConsumerWidget {
  const SportTile({super.key, required this.onOpen, this.size = TileSize.small, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  static Widget _ring(double value, double? goal, String unit, Color color) => RingGauge(
        ratio: goal == null || goal <= 0 ? 0 : value / goal,
        center: '${value.round()}',
        caption: goal == null ? unit : 'von ${goal.round()} $unit',
        color: color,
        semanticLabel: goal == null ? '${value.round()} $unit' : '${value.round()} von ${goal.round()} $unit',
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final today = dateOnly((clock ?? DateTime.now)());
    final intake = intakeOn(ref.watch(nutritionLogsProvider).value ?? const <NutritionLog>[], today);
    final goals = ref.watch(sportGoalsProvider).value ?? const IntakeGoals();
    final workouts = ref.watch(workoutSessionsProvider).value ?? const <WorkoutSession>[];
    final plans = {for (final p in ref.watch(trainingPlansProvider).value ?? const <TrainingPlan>[]) p.id: p.name};
    final last = workouts.firstOrNull;
    final kcal = _ring(intake.kcal, goals.kcal, 'kcal', theme.colorScheme.primary);

    return DashboardCard(
      title: 'Sport heute',
      icon: Icons.fitness_center,
      onTap: onOpen,
      child: size == TileSize.small
          ? Center(child: kcal)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(child: kcal),
                const SizedBox(width: 8),
                Flexible(child: _ring(intake.waterMl, goals.waterMl, 'ml', const Color(0xFF3A86C8))),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TileList(children: [
                    Text(
                      last == null
                          ? 'Noch kein Training.'
                          : 'Zuletzt: ${plans[last.planId] ?? 'Training'}, ${formatDateShort(last.startedAt)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            ref.read(sportRepositoryProvider).addNutrition(today, label: 'Wasser', waterMl: 250),
                        icon: const Icon(Icons.water_drop_outlined, size: 18),
                        label: const Text('+250 ml'),
                      ),
                    ),
                  ]),
                ),
              ],
            ),
    );
  }
}
