import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model.dart';
import '../providers.dart';

/// Öffnet den Editor für einen neuen oder bestehenden Wecker.
Future<void> openAlarmEditor(BuildContext context, {AlarmItem? alarm}) => Navigator.of(context).push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => AlarmEditorPage(alarm: alarm)),
    );

const _addTone = '__neu__';

/// Uhrzeit, Name, Wiederholung, Ton, Lichtwecken und Geräte eines Weckers.
class AlarmEditorPage extends ConsumerStatefulWidget {
  const AlarmEditorPage({super.key, this.alarm});

  final AlarmItem? alarm;

  @override
  ConsumerState<AlarmEditorPage> createState() => _AlarmEditorPageState();
}

class _AlarmEditorPageState extends ConsumerState<AlarmEditorPage> {
  late final AlarmDraft _initial = widget.alarm ?? const AlarmDraft();
  late final _label = TextEditingController(text: _initial.label);
  late var _hour = _initial.hour;
  late var _minute = _initial.minute;
  late final Set<int> _weekdays = {..._initial.weekdays};
  late var _tone = _initial.tone;
  late var _volume = _initial.volume.toDouble();
  late var _fade = _initial.fadeSeconds;
  late var _vibrate = _initial.vibrate;
  late var _snooze = _initial.snoozeMinutes;
  late var _light = _initial.lightMinutes;
  late var _lightColor = _initial.lightColor;
  late final Map<String, TargetMode> _modes = {for (final t in _initial.targets) t.deviceId: t.mode};
  var _previewing = false;
  var _busy = false;

  TonePreview? _preview;

  @override
  void initState() {
    super.initState();
    _preview = ref.read(tonePreviewProvider);
  }

  @override
  void dispose() {
    _label.dispose();
    if (_previewing) _preview?.stop();
    super.dispose();
  }

  AlarmDraft get _draft => AlarmDraft(
        label: _label.text,
        hour: _hour,
        minute: _minute,
        weekdays: _weekdays,
        // Ein gespeicherter Wecker ist an, auch nach dem Bearbeiten.
        enabled: true,
        tone: _tone,
        volume: _volume.round(),
        fadeSeconds: _fade,
        vibrate: _vibrate,
        snoozeMinutes: _snooze,
        lightMinutes: _light,
        lightColor: _lightColor,
        targets: [
          for (final MapEntry(:key, :value) in _modes.entries)
            if (value != TargetMode.ring) AlarmTarget(deviceId: key, mode: value),
        ],
      );

  Future<void> _save() async {
    final repository = ref.read(alarmRepositoryProvider);
    final navigator = Navigator.of(context);
    final existing = widget.alarm;
    if (existing == null) {
      await repository.create(_draft);
    } else {
      await repository.update(existing, _draft);
    }
    navigator.pop();
  }

  Future<void> _delete() async {
    final alarm = widget.alarm;
    if (alarm == null) return;
    final navigator = Navigator.of(context);
    await ref.read(alarmRepositoryProvider).delete(alarm.id);
    navigator.pop();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox(),
      ),
    );
    if (picked != null) {
      setState(() {
        _hour = picked.hour;
        _minute = picked.minute;
      });
    }
  }

  Future<void> _chooseTone(String? key) async {
    if (key == null) return;
    if (key != _addTone) {
      setState(() => _tone = ToneRef.parse(key));
      return;
    }
    final pick = ref.read(pickToneFileProvider);
    if (pick == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      setState(() => _busy = true);
      final file = await pick();
      if (file == null) return;
      final ref0 = await ref.read(alarmRepositoryProvider).addTone(name: file.name, extension: file.extension, bytes: file.bytes);
      if (mounted) setState(() => _tone = ref0);
    } on ArgumentError catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('${error.message}')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePreview() async {
    final preview = _preview;
    if (preview == null) return;
    if (_previewing) {
      await preview.stop();
      if (mounted) setState(() => _previewing = false);
    } else {
      final messenger = ScaffoldMessenger.of(context);
      setState(() => _previewing = true);
      final played = await preview.play(_tone, volume: _volume / 100);
      if (!played) {
        if (mounted) setState(() => _previewing = false);
        messenger.showSnackBar(const SnackBar(content: Text('Diesen Ton kann LifeOS hier nicht vorspielen.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customTones = ref.watch(customTonesProvider).value ?? const <CustomTone>[];
    final devices = ref.watch(alarmDeviceChoicesProvider).value ?? const <AlarmDeviceChoice>[];
    final canPick = ref.watch(pickToneFileProvider) != null;
    final toneItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: 'system', child: Text('Systemton')),
      for (final tone in BuiltinTone.values)
        DropdownMenuItem(value: BuiltinToneRef(tone).key, child: Text(tone.label)),
      for (final tone in customTones) DropdownMenuItem(value: tone.ref.key, child: Text(tone.name)),
      if (_tone is FileToneRef && !customTones.any((t) => t.ref == _tone))
        DropdownMenuItem(value: _tone.key, child: const Text('Gelöschter Ton (Systemton)')),
      if (canPick) const DropdownMenuItem(value: _addTone, child: Text('Eigenen Ton hinzufügen …')),
    ];

    Widget section(String title) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 6),
          child: Text(title, style: theme.textTheme.titleSmall),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.alarm == null ? 'Neuer Wecker' : 'Wecker bearbeiten'),
        actions: [
          if (widget.alarm != null)
            IconButton(tooltip: 'Löschen', icon: const Icon(Icons.delete_outline), onPressed: _delete),
          TextButton(onPressed: _busy ? null : _save, child: const Text('Speichern')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: TextButton(
              onPressed: _pickTime,
              child: Text(
                '${_hour.toString().padLeft(2, '0')}:${_minute.toString().padLeft(2, '0')}',
                style: theme.textTheme.displayMedium,
              ),
            ),
          ),
          TextField(
            controller: _label,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Name', hintText: 'z. B. Aufstehen'),
          ),
          section('Wiederholen'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var day = 1; day <= 7; day++)
                FilterChip(
                  label: Text(const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][day - 1]),
                  selected: _weekdays.contains(day),
                  onSelected: (selected) => setState(() => selected ? _weekdays.add(day) : _weekdays.remove(day)),
                ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              TextButton(onPressed: () => setState(() => _weekdays..clear()..addAll({1, 2, 3, 4, 5})), child: const Text('Mo–Fr')),
              TextButton(onPressed: () => setState(() => _weekdays..clear()..addAll({1, 2, 3, 4, 5, 6, 7})), child: const Text('Täglich')),
              TextButton(onPressed: () => setState(_weekdays.clear), child: const Text('Einmalig')),
            ],
          ),
          section('Ton'),
          Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _tone.key,
                  items: toneItems,
                  onChanged: _busy ? null : _chooseTone,
                ),
              ),
              if (_preview != null)
                IconButton(
                  tooltip: _previewing ? 'Anhören beenden' : 'Anhören',
                  icon: Icon(_previewing ? Icons.stop_circle_outlined : Icons.play_circle_outline),
                  onPressed: _togglePreview,
                ),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.volume_down),
              Expanded(
                child: Slider(
                  value: _volume,
                  max: 100,
                  divisions: 20,
                  label: '${_volume.round()} %',
                  onChanged: (value) => setState(() => _volume = value),
                ),
              ),
              const Icon(Icons.volume_up),
            ],
          ),
          DropdownButtonFormField<int>(
            initialValue: const [0, 15, 30, 60, 120].contains(_fade) ? _fade : 30,
            decoration: const InputDecoration(labelText: 'Langsam lauter werden'),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Aus')),
              DropdownMenuItem(value: 15, child: Text('15 Sekunden')),
              DropdownMenuItem(value: 30, child: Text('30 Sekunden')),
              DropdownMenuItem(value: 60, child: Text('1 Minute')),
              DropdownMenuItem(value: 120, child: Text('2 Minuten')),
            ],
            onChanged: (value) => setState(() => _fade = value ?? _fade),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Vibrieren'),
            value: _vibrate,
            onChanged: (value) => setState(() => _vibrate = value),
          ),
          DropdownButtonFormField<int>(
            initialValue: const [5, 9, 10, 15].contains(_snooze) ? _snooze : 9,
            decoration: const InputDecoration(labelText: 'Schlummern'),
            items: [for (final m in const [5, 9, 10, 15]) DropdownMenuItem(value: m, child: Text('$m Minuten'))],
            onChanged: (value) => setState(() => _snooze = value ?? _snooze),
          ),
          section('Lichtwecken'),
          DropdownButtonFormField<int>(
            initialValue: const [0, 5, 10, 15, 30].contains(_light) ? _light : 0,
            decoration: const InputDecoration(labelText: 'Licht vor dem Klingeln'),
            items: [
              const DropdownMenuItem(value: 0, child: Text('Aus')),
              for (final m in const [5, 10, 15, 30]) DropdownMenuItem(value: m, child: Text('$m Minuten vorher')),
            ],
            onChanged: (value) => setState(() => _light = value ?? _light),
          ),
          if (_light > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < lightColorValues.length; i++)
                  ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: Color(lightColorValues[i])),
                    label: Text(lightColorNames[i]),
                    selected: _lightColor == i,
                    onSelected: (_) => setState(() => _lightColor = i),
                  ),
              ],
            ),
            Text(
              'Die Weckansicht geht vorher an, die Farbe wird langsam heller. Auf dem Handy auch bei gesperrtem Bildschirm, am PC im LifeOS-Fenster.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (devices.isNotEmpty) ...[
            section('Geräte'),
            for (final device in devices)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(device.isThisDevice ? '${device.name} (dieses Gerät)' : device.name),
                    const SizedBox(height: 4),
                    SegmentedButton<TargetMode>(
                      showSelectedIcon: false,
                      segments: [for (final m in TargetMode.values) ButtonSegment(value: m, label: Text(m.label))],
                      selected: {_modes[device.id] ?? TargetMode.ring},
                      onSelectionChanged: (s) => setState(() => _modes[device.id] = s.first),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
