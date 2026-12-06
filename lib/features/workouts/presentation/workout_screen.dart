import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../exercises/data/exercise.dart';
import '../data/set_entry.dart';
import '../data/workout.dart';
import '../data/workout_exercise.dart';

class WorkoutScreen extends ConsumerStatefulWidget {
  const WorkoutScreen({required this.workoutId, super.key});
  final String workoutId;

  @override
  ConsumerState<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends ConsumerState<WorkoutScreen> {
  List<WorkoutExercise> _items = [];
  final Map<String, List<SetEntry>> _sets = {};
  Workout? _workout;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    // Bez spinneru při každém reloadu, jinak se ztratí scroll pozice seznamu.
    final repo = ref.read(workoutRepositoryProvider);
    _workout = await repo.getWorkout(widget.workoutId);
    final items = await repo.getWorkoutExercises(widget.workoutId);
    _sets.clear();
    for (final we in items) {
      _sets[we.id] = await repo.getSets(we.id);
    }
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _renameWorkout() async {
    if (_workout == null) return;
    final ctrl = TextEditingController(text: _workout!.name ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Přejmenovat trénink'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Název')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Zrušit')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Uložit')),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(workoutRepositoryProvider).renameWorkout(widget.workoutId, ctrl.text.trim().isEmpty ? null : ctrl.text.trim());
      await _reload();
    }
  }

  Future<void> _addExercise() async {
    final repo = ref.read(exerciseRepositoryProvider);
    final exercises = await repo.getAll();
    if (!mounted) return;
    if (exercises.isEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Žádné cviky'),
          content: const Text('Nejdřív přidej cviky v knihovně.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Zrušit')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Otevřít knihovnu')),
          ],
        ),
      );
      if (go == true && mounted) context.push('/exercises');
      return;
    }
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => _ExercisePickerDialog(exercises),
    );
    if (selected != null) {
      await ref.read(workoutRepositoryProvider).addExerciseToWorkout(widget.workoutId, selected);
      await _reload();
    }
  }

  Future<void> _addSet(String weId, SetType type) async {
    await ref.read(workoutRepositoryProvider).addSet(weId, type);
    await _reload();
  }

  Future<void> _deleteSet(String setId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Smazat sérii?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Zrušit')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Smazat'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(workoutRepositoryProvider).deleteSet(setId);
      await _reload();
    }
  }

  Future<void> _deleteExercise(String weId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Odebrat cvik z tréninku?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Zrušit')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Odebrat'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(workoutRepositoryProvider).removeExerciseFromWorkout(weId);
      await _reload();
    }
  }

  Future<void> _updateSet(SetEntry s) async {
    await ref.read(workoutRepositoryProvider).updateSet(s);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_workout?.displayName ?? 'Trénink'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            tooltip: 'Přejmenovat',
            onPressed: _renameWorkout,
          ),
          IconButton(
            icon: const Icon(Icons.home),
            tooltip: 'Hlavní menu',
            onPressed: () => context.go('/'),
          ),
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/');
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final we in _items) _buildExerciseCard(we),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _addExercise,
            icon: const Icon(Icons.add),
            label: const Text('Přidat cvik'),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseCard(WorkoutExercise we) {
    final sets = _sets[we.id] ?? [];
    final warmups = sets.where((s) => s.type == SetType.warmup).toList();
    final workings = sets.where((s) => s.type == SetType.working).toList();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(we.exerciseName ?? 'Cvik',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _deleteExercise(we.id),
                ),
              ],
            ),
            const Text('Warm-up', style: TextStyle(fontWeight: FontWeight.w600)),
            ...warmups.map((s) => _setRow(s)),
            TextButton.icon(
              onPressed: () => _addSet(we.id, SetType.warmup),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Warm-up série'),
            ),
            const SizedBox(height: 4),
            const Text('Pracovní série', style: TextStyle(fontWeight: FontWeight.w600)),
            ...workings.map((s) => _setRow(s)),
            TextButton.icon(
              onPressed: () => _addSet(we.id, SetType.working),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Pracovní série'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _setRow(SetEntry s) {
    final isWarmup = s.type == SetType.warmup;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 44,
            decoration: BoxDecoration(
              color: isWarmup ? const Color(0xFF0D9488) : const Color(0xFFF97316),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 80,
            child: TextFormField(
              initialValue: s.weight == 0 ? '' : s.weight.toString(),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'váha'),
              onChanged: (v) {
                s.weight = double.tryParse(v) ?? 0;
              },
              onEditingComplete: () => _updateSet(s),
              onTapOutside: (_) => _updateSet(s),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 70,
            child: TextFormField(
              initialValue: s.reps == 0 ? '' : s.reps.toString(),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'reps'),
              onChanged: (v) {
                s.reps = int.tryParse(v) ?? 0;
              },
              onEditingComplete: () => _updateSet(s),
              onTapOutside: (_) => _updateSet(s),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextFormField(
              initialValue: s.note,
              decoration: const InputDecoration(labelText: 'poznámka'),
              onChanged: (v) {
                s.note = v;
              },
              onEditingComplete: () => _updateSet(s),
              onTapOutside: (_) => _updateSet(s),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => _deleteSet(s.id),
          ),
        ],
      ),
    );
  }
}

const _foldMap = {
  'á': 'a', 'č': 'c', 'ď': 'd', 'é': 'e', 'ě': 'e', 'í': 'i',
  'ň': 'n', 'ó': 'o', 'ř': 'r', 'š': 's', 'ť': 't', 'ú': 'u',
  'ů': 'u', 'ý': 'y', 'ž': 'z',
};

String _fold(String s) =>
    s.toLowerCase().split('').map((c) => _foldMap[c] ?? c).join();

class _ExercisePickerDialog extends StatefulWidget {
  const _ExercisePickerDialog(this.exercises);
  final List<Exercise> exercises;

  @override
  State<_ExercisePickerDialog> createState() => _ExercisePickerDialogState();
}

class _ExercisePickerDialogState extends State<_ExercisePickerDialog> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _fold(_search.text.trim());
    final filtered = q.isEmpty
        ? widget.exercises
        : widget.exercises.where((e) => _fold(e.name).contains(q)).toList();
    return AlertDialog(
      title: const Text('Výběr cviku'),
      content: SizedBox(
        width: double.maxFinite,
        height: MediaQuery.of(context).size.height * 0.55,
        child: Column(
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Hledat cvik',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('Nic nenalezeno'))
                  : ListView(
                      children: [
                        for (final e in filtered)
                          ListTile(
                            title: Text(e.name),
                            subtitle: e.muscleGroupName == null
                                ? null
                                : Text(e.muscleGroupName!),
                            onTap: () => Navigator.pop(context, e.id),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Zrušit'),
        ),
      ],
    );
  }
}
