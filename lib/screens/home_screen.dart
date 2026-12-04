import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/project.dart';
import '../providers/studio_provider.dart';
import '../services/presets.dart';
import '../widgets/scene_player.dart';
import '../widgets/controls.dart';
import 'editor_screen.dart';
import 'settings_screen.dart';
import 'export_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String query = '';
  bool recent = true;
  void open(WallProject p) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => EditorScreen(project: p.snapshot()),
    ),
  );
  Future<void> create() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your next moving masterpiece',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('Start with a blank canvas'),
                onTap: () => Navigator.pop(ctx, 'blank'),
              ),
              for (final name in presetNames)
                ListTile(
                  leading: Icon(
                    [
                      Icons.bolt,
                      Icons.layers,
                      Icons.swipe,
                      Icons.auto_awesome,
                      Icons.dark_mode,
                    ][presetNames.indexOf(name)],
                  ),
                  title: Text(name),
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: () => Navigator.pop(ctx, name),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final p = chosen == 'blank' ? WallProject() : preset(chosen);
    await context.read<StudioProvider>().save(p);
    if (mounted) open(p);
  }

  @override
  Widget build(BuildContext context) {
    final studio = context.watch<StudioProvider>();
    final projects =
        studio.projects
            .where((p) => p.name.toLowerCase().contains(query.toLowerCase()))
            .toList()
          ..sort(
            (a, b) => recent
                ? b.edited.compareTo(a.edited)
                : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'LIVEWALL / STUDIO',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.8,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Import .livewall',
            icon: const Icon(Icons.file_open_outlined),
            onPressed: () => guarded(context, () async {
              final p = await studio.storage.importProject();
              if (p != null) {
                await studio.save(p);
                if (mounted) open(p);
              }
            }),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => guarded(context, create),
        icon: const Icon(Icons.add),
        label: const Text('New project'),
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Make your screen\nfeel alive.',
                    style: TextStyle(
                      fontSize: 38,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'YOUR IMAGES. YOUR INTERACTIONS.',
                    style: TextStyle(
                      color: Color(0xff8a8e9e),
                      fontSize: 11,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          onChanged: (v) => setState(() => query = v),
                          decoration: const InputDecoration(
                            hintText: 'Search your projects',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<bool>(
                        tooltip: 'Sort projects',
                        initialValue: recent,
                        onSelected: (v) => setState(() => recent = v),
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: true,
                            child: Text('Recent'),
                          ),
                          const PopupMenuItem(
                            value: false,
                            child: Text('Name'),
                          ),
                        ],
                        icon: const Icon(Icons.sort),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      const Text(
                        'MY PROJECTS',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.6,
                          fontSize: 12,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${projects.length} scenes',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ),
          if (projects.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: Text(
                  'No scenes here yet. Create a project or import a .livewall file.',
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
            sliver: SliverLayoutBuilder(
              builder: (ctx, c) => SliverGrid(
                delegate: SliverChildBuilderDelegate((ctx, i) {
                  final p = projects[i];
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => open(p),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ScenePlayer(
                                  key: ValueKey('${p.id}${p.edited}'),
                                  project: p,
                                ),
                                const Positioned(
                                  top: 10,
                                  left: 10,
                                  child: Chip(
                                    label: Text(
                                      'LIVE',
                                      style: TextStyle(fontSize: 9),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 4, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (v) => guarded(context, () async {
                                  if (v == 'edit') open(p);
                                  if (v == 'apply' && mounted) {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            ExportScreen(project: p),
                                      ),
                                    );
                                  }
                                  if (v == 'duplicate') {
                                    await studio.duplicate(p);
                                  }
                                  if (v == 'delete' && context.mounted) {
                                    final yes = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text(
                                          'Delete this project?',
                                        ),
                                        content: Text(p.name),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: const Text('Cancel'),
                                          ),
                                          FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: const Text('Delete'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (yes == true) await studio.remove(p);
                                  }
                                }),
                                itemBuilder: (_) =>
                                    ['apply', 'edit', 'duplicate', 'delete']
                                        .map(
                                          (v) => PopupMenuItem(
                                            value: v,
                                            child: Text(
                                              v[0].toUpperCase() +
                                                  v.substring(1),
                                            ),
                                          ),
                                        )
                                        .toList(),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          child: Text(
                            '${p.edited.day}/${p.edited.month}/${p.edited.year}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }, childCount: projects.length),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: c.crossAxisExtent > 700 ? 4 : 2,
                  childAspectRatio: .6,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 10,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
