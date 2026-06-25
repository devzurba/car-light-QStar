import 'package:flutter/material.dart';

import '../ble/ble_manager.dart';
import '../theme.dart';
import 'widgets/headlight_preview.dart';
import 'widgets/section_card.dart';

class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  final _ble = BleManager.instance;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Control',
            style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          ListenableBuilder(
            listenable: _ble,
            builder: (_, __) => Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Text(
                  '${_ble.connectedCount} '
                  'light${_ble.connectedCount == 1 ? '' : 's'}',
                  style: const TextStyle(
                      color: AppTheme.textMuted, fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _ble,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (_ble.connectedCount >= 2) ...[
                _deviceSelector(),
                const SizedBox(height: 8),
              ],
              HeadlightPreview(
                amber: _ble.currentAmber,
                brightness: _ble.currentBrightness,
                on: _ble.currentMasterOn,
              ),
              const SizedBox(height: 16),
              _powerRow(),
              const SizedBox(height: 16),
              _colorCard(),
              const SizedBox(height: 16),
              _brightnessCard(),
              const SizedBox(height: 16),
              _presetsCard(),
              const SizedBox(height: 16),
              _effectCard(),
              const SizedBox(height: 16),
              _sequencesCard(),
              const SizedBox(height: 16),
              _extrasRow(),
            ],
          );
        },
      ),
    );
  }

  // ── Device selector ────────────────────────────────────────────────────────
  Widget _deviceSelector() {
    final devices = _ble.connected.values.toList();
    final selectedId = _ble.targetDevice?.id ?? 'both';
    return SegmentedButton<String>(
      style: SegmentedButton.styleFrom(
        backgroundColor: AppTheme.surfaceHigh,
        selectedBackgroundColor: AppTheme.amber.withValues(alpha: 0.18),
        selectedForegroundColor: AppTheme.amber,
        foregroundColor: AppTheme.textPrimary,
        side: const BorderSide(color: AppTheme.hairline),
      ),
      segments: [
        const ButtonSegment(
          value: 'both',
          icon: Icon(Icons.merge, size: 16),
          label: Text('Both'),
        ),
        ...devices.map((d) {
          final raw = d.name;
          final tildeIdx = raw.indexOf('~');
          final label = tildeIdx >= 0 && tildeIdx < raw.length - 1
              ? raw.substring(tildeIdx + 1)
              : raw;
          return ButtonSegment(
            value: d.id,
            label: Text(label),
          );
        }),
      ],
      selected: {selectedId},
      onSelectionChanged: (sel) {
        final id = sel.first;
        _ble.setTarget(id == 'both' ? null : _ble.connected[id]);
      },
    );
  }

  // ── Power ──────────────────────────────────────────────────────────────────
  Widget _powerRow() {
    final on = _ble.currentMasterOn;
    return SectionCard(
      child: Row(
        children: [
          Icon(Icons.power_settings_new,
              color: on ? AppTheme.ok : AppTheme.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(on ? 'Lights on' : 'Lights off',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          Switch(
            value: on,
            activeThumbColor: AppTheme.ok,
            onChanged: (v) => _ble.setPower(v),
          ),
        ],
      ),
    );
  }

  // ── White ↔ Amber balance ───────────────────────────────────────────────
  Widget _colorCard() {
    final a = _ble.currentAmber;
    return SectionCard(
      title: 'Color blend',
      trailing: Text(
        a == 0
            ? 'White'
            : a == 100
                ? 'Amber'
                : '${100 - a}% W · $a% A',
        style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
      ),
      child: Column(
        children: [
          GradientSlider(
            value: a.toDouble(),
            min: 0,
            max: 100,
            gradient: const [AppTheme.white, AppTheme.warm, AppTheme.amber],
            onChanged: (v) => _ble.setAmber(v.round()),
            onChangeEnd: (v) => _ble.setAmber(v.round(), immediate: true),
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('White', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              Text('Amber', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }

  // ── Brightness ──────────────────────────────────────────────────────────────
  Widget _brightnessCard() {
    final b = _ble.currentBrightness;
    return SectionCard(
      title: 'Brightness',
      trailing: Text('$b%',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
      child: GradientSlider(
        value: b.toDouble(),
        min: 5,
        max: 100,
        gradient: [
          AppTheme.amber.withValues(alpha: 0.15),
          AppTheme.amber,
        ],
        onChanged: (v) => _ble.setBrightness(v.round()),
        onChangeEnd: (v) => _ble.setBrightness(v.round(), immediate: true),
      ),
    );
  }

  // ── Quick presets ──────────────────────────────────────────────────────────
  Widget _presetsCard() {
    return SectionCard(
      title: 'Quick presets',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _presetGroup('White', AppTheme.white, amber: 0),
          const SizedBox(height: 12),
          _presetGroup('Amber', AppTheme.amber, amber: 100),
          const SizedBox(height: 12),
          _presetGroup('Warm', AppTheme.warm, amber: 50),
          const SizedBox(height: 16),
          const Text('BLENDS',
              style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _BlendChipData('Road', 67),
              _BlendChipData('Weather', 82),
              _BlendChipData('Cool', 20),
              _BlendChipData('Soft', 33),
              _BlendChipData('Half', 50),
            ].map(_blendChip).toList(),
          ),
        ],
      ),
    );
  }

  Widget _presetGroup(String label, Color swatch, {required int amber}) {
    return Row(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: swatch,
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.hairline),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
            width: 56,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600))),
        const SizedBox(width: 4),
        ...[100, 75, 50].map((level) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _intensityButton(label, amber, level),
            )),
      ],
    );
  }

  Widget _intensityButton(String label, int amber, int level) {
    final selected =
        _ble.currentAmber == amber && _ble.currentBrightness == level;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _ble.applyPreset(amber: amber, brightness: level),
      child: Container(
        width: 46,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.amber.withValues(alpha: 0.18)
              : AppTheme.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? AppTheme.amber : AppTheme.hairline),
        ),
        child: Text('$level%',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color:
                    selected ? AppTheme.amber : AppTheme.textPrimary)),
      ),
    );
  }

  Widget _blendChip(_BlendChipData d) {
    final selected = _ble.currentAmber == d.amber;
    return ActionChip(
      label: Text(d.label),
      backgroundColor: selected
          ? AppTheme.amber.withValues(alpha: 0.18)
          : AppTheme.surfaceHigh,
      side: BorderSide(color: selected ? AppTheme.amber : AppTheme.hairline),
      labelStyle: TextStyle(
          color: selected ? AppTheme.amber : AppTheme.textPrimary,
          fontWeight: FontWeight.w600),
      onPressed: () => _ble.applyPreset(amber: d.amber),
    );
  }

  // ── Effects ────────────────────────────────────────────────────────────────
  Widget _effectCard() {
    const names = ['Static', 'Flash White', 'Flash Amber', 'Flash Both'];
    const icons = [
      Icons.lightbulb_outline,
      Icons.flash_on,
      Icons.flash_on,
      Icons.flash_on,
    ];
    const tints = [
      AppTheme.textMuted,
      AppTheme.white,
      AppTheme.amber,
      AppTheme.warm,
    ];
    return SectionCard(
      title: 'Effect',
      child: Row(
        children: List.generate(4, (i) {
          final selected = _ble.currentEffect == i;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < 3 ? 8 : 0),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _ble.setEffect(i),
                child: Container(
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppTheme.amber.withValues(alpha: 0.18)
                        : AppTheme.surfaceHigh,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color:
                            selected ? AppTheme.amber : AppTheme.hairline),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icons[i],
                          size: 18,
                          color: selected ? AppTheme.amber : tints[i]),
                      const SizedBox(height: 6),
                      Text(names[i],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11,
                              height: 1.1,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? AppTheme.amber
                                  : AppTheme.textPrimary)),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── Flow toggle + timer ─────────────────────────────────────────────────
  Widget _extrasRow() {
    final flowOn = _ble.currentFlowOn;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _ble.setFlow(!flowOn),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color:
                        flowOn ? AppTheme.danger : AppTheme.hairline),
              ),
              child: Row(
                children: [
                  Icon(Icons.animation,
                      color: flowOn
                          ? AppTheme.danger
                          : AppTheme.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Flow',
                            style:
                                TextStyle(fontWeight: FontWeight.w600)),
                        Text(flowOn ? 'On' : 'Off',
                            style: const TextStyle(
                                color: AppTheme.textMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _openTimerSheet,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.hairline),
              ),
              child: const Row(
                children: [
                  Icon(Icons.timer_outlined, color: AppTheme.textMuted),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Timer',
                            style:
                                TextStyle(fontWeight: FontWeight.w600)),
                        Text('Auto-off',
                            style: TextStyle(
                                color: AppTheme.textMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Sequence effects ────────────────────────────────────────────────────────
  Widget _sequencesCard() {
    final seq = _ble.activeSequence;
    return SectionCard(
      title: 'Sequences',
      trailing: seq != null
          ? GestureDetector(
              onTap: _ble.stopSequence,
              child: const Text('Stop',
                  style: TextStyle(
                      color: AppTheme.danger,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            )
          : null,
      child: Column(
        children: [
          Row(children: [
            Expanded(child: _seqButton(SequenceEffect.chase)),
            const SizedBox(width: 8),
            Expanded(child: _seqButton(SequenceEffect.dance)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _seqButton(SequenceEffect.breathe)),
            const SizedBox(width: 8),
            Expanded(child: _seqButton(SequenceEffect.wave)),
          ]),
        ],
      ),
    );
  }

  Widget _seqButton(SequenceEffect e) {
    final isActive = _ble.activeSequence == e;
    final needsDuo = e != SequenceEffect.breathe;
    final enabled = !needsDuo || _ble.connectedCount >= 2;

    final (label, icon, desc) = switch (e) {
      SequenceEffect.chase   => ('Chase',   Icons.swap_horiz,   'Ping-pong left ↔ right'),
      SequenceEffect.dance   => ('Dance',   Icons.music_note,   'R → L → both → pause'),
      SequenceEffect.breathe => ('Breathe', Icons.air,          'Fade in and out'),
      SequenceEffect.wave    => ('Wave',    Icons.waves,        'Smooth crossfade'),
    };

    final fgColor = isActive
        ? AppTheme.amber
        : enabled
            ? AppTheme.textPrimary
            : AppTheme.textMuted;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: enabled
          ? () => isActive ? _ble.stopSequence() : _ble.startSequence(e)
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: isActive
              ? AppTheme.amber.withValues(alpha: 0.18)
              : enabled
                  ? AppTheme.surfaceHigh
                  : AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: isActive ? AppTheme.amber : AppTheme.hairline),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: fgColor),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: fgColor)),
                  Text(desc,
                      style: const TextStyle(
                          fontSize: 11, color: AppTheme.textMuted)),
                ],
              ),
            ),
            if (isActive)
              const Icon(Icons.stop_circle_outlined,
                  size: 16, color: AppTheme.amber),
          ],
        ),
      ),
    );
  }

  void _openTimerSheet() {
    int minutes = 30;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheet) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Auto-off timer',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text('Turn the lights off after a delay.',
                      style: TextStyle(color: AppTheme.textMuted)),
                  const SizedBox(height: 20),
                  Text('$minutes minutes',
                      style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.amber)),
                  Slider(
                    value: minutes.toDouble(),
                    min: 1,
                    max: 240,
                    activeColor: AppTheme.amber,
                    onChanged: (v) => setSheet(() => minutes = v.round()),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.amber,
                          foregroundColor: Colors.black),
                      onPressed: () {
                        _ble.setTimer(minutes);
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: AppTheme.surfaceHigh,
                            content: Text('Auto-off set for $minutes minutes'),
                          ),
                        );
                      },
                      child: const Text('Set timer'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _BlendChipData {
  const _BlendChipData(this.label, this.amber);
  final String label;
  final int amber;
}
