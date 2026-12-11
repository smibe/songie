import 'dart:async';

import 'package:flutter/material.dart';

import '../settings/songie_settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({required this.settings, super.key});

  final SongieSettings settings;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: AnimatedBuilder(
        animation: settings,
        builder: (context, _) {
          return ListView(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 24, 24, 8),
                child: Text(
                  'Darstellung',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System'),
                      icon: Icon(Icons.settings_brightness_outlined),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Hell'),
                      icon: Icon(Icons.light_mode_outlined),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dunkel'),
                      icon: Icon(Icons.dark_mode_outlined),
                    ),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (selection) {
                    unawaited(settings.setThemeMode(selection.first));
                  },
                ),
              ),
              const Divider(height: 32),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                title: const Text('Bildschirm beim Lesen anlassen'),
                subtitle: const Text(
                  'Der Bildschirm bleibt eingeschaltet, solange ein Lied geöffnet ist und Browser sowie Gerät dies unterstützen.',
                ),
                value: settings.keepScreenOnWhileReading,
                onChanged: (value) {
                  unawaited(settings.setKeepScreenOnWhileReading(value));
                },
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                title: const Text('Automatisches Scrollen anbieten'),
                subtitle: const Text(
                  'Start- und Pause-Steuerung in der Songansicht anzeigen.',
                ),
                value: settings.autoScrollEnabled,
                onChanged: (value) {
                  unawaited(settings.setAutoScrollEnabled(value));
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
                child: Row(
                  children: [
                    const Expanded(child: Text('Standard-Scrolltempo')),
                    Text('${settings.autoScrollSpeed.round()} px/s'),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Slider.adaptive(
                  min: SongieSettings.minAutoScrollSpeed,
                  max: SongieSettings.maxAutoScrollSpeed,
                  divisions: 18,
                  value: settings.autoScrollSpeed,
                  onChanged: (value) {
                    unawaited(settings.setAutoScrollSpeed(value));
                  },
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  'Wird als Vorgabe für neu geöffnete Lieder verwendet. '
                  'Das Tempo kann im Lied jederzeit angepasst werden.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                title: const Text('Gitarrenakkorde anzeigen'),
                subtitle: const Text(
                  'Akkordsymbole über dem Liedtext anzeigen.',
                ),
                value: settings.showChords,
                onChanged: (value) {
                  unawaited(settings.setShowChords(value));
                },
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                child: Row(
                  children: [
                    const Expanded(child: Text('Schriftgröße des Liedtexts')),
                    Text(settings.lyricsFontSize.round().toString()),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Slider.adaptive(
                  min: SongieSettings.minLyricsFontSize,
                  max: SongieSettings.maxLyricsFontSize,
                  divisions: 10,
                  value: settings.lyricsFontSize,
                  onChanged: (value) {
                    unawaited(settings.setLyricsFontSize(value));
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
