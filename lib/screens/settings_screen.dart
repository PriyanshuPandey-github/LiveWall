import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/studio_provider.dart';
import '../widgets/controls.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<StudioProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Studio settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SwitchListTile(
            title: const Text('Battery saver'),
            subtitle: const Text(
              'Cap scenes at 30 FPS. Wallpapers always pause when hidden.',
            ),
            value: s.saver,
            onChanged: (v) => guarded(context, () async {
              s.saver = v;
              await s.settings();
            }),
          ),
          Choice(
            title: 'Quality',
            value: s.quality,
            values: const ['Low', 'Medium', 'High', 'Ultra'],
            text: (v) => v,
            onChanged: (v) => guarded(context, () async {
              s.quality = v;
              await s.settings();
            }),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Low: 20 FPS • Medium: 30 FPS • High: 45 FPS • Ultra: 60 FPS\nWallpaper rendering: 50% / 65% / 85% / 100% of screen resolution. MP4 exports use 360 × 780 at 30 FPS. Reapply a wallpaper after changing settings.',
            ),
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.photo_library_outlined),
            title: Text('Gallery and files'),
            subtitle: Text(
              'The system picker grants access only to selected files. Imported media is copied into private app storage.',
            ),
          ),
          const ListTile(
            leading: Icon(Icons.camera_alt_outlined),
            title: Text('Camera'),
            subtitle: Text(
              'Requested when you choose Camera. If access is denied, use Gallery or Files.',
            ),
          ),
          const ListTile(
            leading: Icon(Icons.screen_rotation),
            title: Text('Motion sensors'),
            subtitle: Text(
              'Uses standard motion sensors without a runtime permission. Devices without sensors can test triggers from the preview panel.',
            ),
          ),
          const ListTile(
            leading: Icon(Icons.wallpaper),
            title: Text('Wallpaper'),
            subtitle: Text(
              'Android shows its own confirmation screen. Lock-screen and Both availability depend on your launcher and Android version.',
            ),
          ),
          const Divider(),
          const Text(
            'Offline by design. No account, analytics, uploads, or background network traffic. HTTPS requests happen only when you import an image by URL. Projects can contain personal images: share them intentionally.',
          ),
        ],
      ),
    );
  }
}
