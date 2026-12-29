import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home_shell.dart';
import '../../app/providers.dart';
import '../../app/widgets/motion.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../domain/catalog.dart';

/// Equipment grid with search by exercise code or name (spec 7.5). Reads only
/// bundled assets, so it works offline and without signing in.
class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Catalog')),
      body: catalog.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load the catalog.\n$e')),
        data: (catalog) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search code or name (e.g. 022, row)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: _query.trim().isEmpty
                  ? _EquipmentGrid(catalog: catalog)
                  : _SearchResults(catalog: catalog, query: _query),
            ),
          ],
        ),
      ),
    );
  }
}

class _EquipmentGrid extends StatelessWidget {
  const _EquipmentGrid({required this.catalog});

  final Catalog catalog;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(16, 0, 16, HomeShell.bottomInset(context)),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.82,
      ),
      itemCount: catalog.equipment.length,
      itemBuilder: (context, i) {
        final equipment = catalog.equipment[i];
        return FadeSlideIn(
          index: i.clamp(0, 6),
          child: Pressable(
            onTap: () => context.go(Routes.equipment(equipment.id)),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Center(
                        child: Hero(
                          tag: 'equipment-art-${equipment.id}',
                          child: SvgPicture.asset(equipment.artAsset),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      equipment.name,
                      style: text.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${equipment.id} · ${_codeRange(equipment)}',
                      style: text.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// "001-005, 071".
  static String _codeRange(Equipment e) {
    final runs = <List<String>>[];
    for (final code in e.exerciseCodes) {
      final next =
          runs.isNotEmpty && int.parse(code) == int.parse(runs.last.last) + 1;
      next ? runs.last.add(code) : runs.add([code]);
    }
    return [
      for (final r in runs) r.length == 1 ? r.first : '${r.first}-${r.last}',
    ].join(', ');
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.catalog, required this.query});

  final Catalog catalog;
  final String query;

  @override
  Widget build(BuildContext context) {
    final results = catalog.search(query);
    if (results.isEmpty) {
      return const Center(child: Text('No matching exercises.'));
    }
    return ListView.builder(
      padding: EdgeInsets.only(bottom: HomeShell.bottomInset(context)),
      itemCount: results.length,
      itemBuilder: (context, i) {
        final exercise = results[i];
        final equipment = catalog.equipmentById(exercise.equipmentId)!;
        return ListTile(
          leading: SvgPicture.asset(
            exercise.illustrationAsset,
            width: 48,
            height: 48,
          ),
          title: Text('${exercise.code} · ${exercise.name}'),
          subtitle: Text(equipment.name),
          onTap: () => context.push(Routes.exercise(exercise.code)),
        );
      },
    );
  }
}
