// Editor del brano: titolo, BPM, catena di 8 slot, effetto e parametri dello slot selezionato.
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../model/catalog.dart';
import '../model/setlist.dart';
import 'display_painter.dart';
import 'widgets.dart';

class PresetEditor extends StatelessWidget {
  const PresetEditor({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final song = state.song;
    final c = state.catalog;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        LayoutBuilder(builder: (context, box) {
          final title = SyncedField(
            key: ValueKey('title-${identityHashCode(song)}'),
            label: 'Titolo del brano',
            value: song.title,
            maxLength: Limits.maxTitle,
            onChanged: state.setTitle,
          );
          // stretto: BPM sotto il titolo
          if (box.maxWidth < 640) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              title,
              const SizedBox(height: 12),
              _BpmField(state: state),
            ]);
          }
          return Row(children: [Expanded(child: title), const SizedBox(width: 16), _BpmField(state: state)]);
        }),
        const SizedBox(height: 20),
        CpuBar(cpu: song.cpu(c), max: c.cpuMax),
        const SizedBox(height: 20),
        Text('Catena (trascina per scambiare due slot)', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 8),
        _Chain(state: state),
        const SizedBox(height: 20),
        if (state.slotIndex != null) _SlotEditor(state: state),
      ],
    );
  }
}

class _BpmField extends StatefulWidget {
  const _BpmField({required this.state});
  final AppState state;

  @override
  State<_BpmField> createState() => _BpmFieldState();
}

class _BpmFieldState extends State<_BpmField> {
  final _taps = <DateTime>[];

  void _tap() {
    final now = DateTime.now();
    if (_taps.isNotEmpty && now.difference(_taps.last).inMilliseconds > 2000) _taps.clear();
    _taps.add(now);
    if (_taps.length > 6) _taps.removeAt(0);
    if (_taps.length >= 2) {
      final ms = _taps.last.difference(_taps.first).inMilliseconds / (_taps.length - 1);
      widget.state.setBpm((60000 / ms).round());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return Row(children: [
      IconButton(tooltip: 'BPM −1', onPressed: () => s.setBpm(s.song.bpm - 1), icon: const Icon(Icons.remove)),
      SyncedField(
        key: ValueKey('bpm-${identityHashCode(s.song)}'),
        width: 92,
        label: 'BPM',
        value: '${s.song.bpm}',
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        onChanged: (v) {
          final n = int.tryParse(v);
          if (n != null && n >= Limits.minBpm && n <= Limits.maxBpm) s.setBpm(n);
        },
        onSubmitted: (v) {
          final n = int.tryParse(v);
          if (n != null) s.setBpm(n);
        },
      ),
      IconButton(tooltip: 'BPM +1', onPressed: () => s.setBpm(s.song.bpm + 1), icon: const Icon(Icons.add)),
      const SizedBox(width: 4),
      OutlinedButton(onPressed: _tap, child: const Text('TAP')),
    ]);
  }
}

class _Chain extends StatelessWidget {
  const _Chain({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final song = state.song;
    final bypassed = !song.anyOn;
    return Wrap(
      spacing: 4,
      runSpacing: 8,
      children: [
        for (var i = 0; i < song.slots.length; i++)
          DragTarget<int>(
            onWillAcceptWithDetails: (d) => d.data != i,
            onAcceptWithDetails: (d) => state.swapSlots(d.data, i),
            builder: (context, cand, _) {
              final icon = SlotIcon(slot: song.slots[i], catalog: state.catalog, selected: state.slotIndex == i, bypassed: bypassed);
              return Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: cand.isNotEmpty ? Colors.white10 : null,
                ),
                padding: const EdgeInsets.all(2),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Draggable<int>(
                    data: i,
                    feedback: Material(color: Colors.transparent, child: icon),
                    childWhenDragging: Opacity(opacity: 0.3, child: icon),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => state.selectSlot(i),
                      child: icon,
                    ),
                  ),
                  Text('${i + 1}', style: const TextStyle(fontSize: 11, color: DC.dim)),
                ]),
              );
            },
          ),
      ],
    );
  }
}

class _SlotEditor extends StatelessWidget {
  const _SlotEditor({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final i = state.slotIndex!;
    final slot = state.slot;
    final c = state.catalog;
    final m = slot == null ? null : c.byId(slot.fx);
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: const Color(0xFF15181C),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Slot ${i + 1}', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(width: 20),
            Expanded(child: _FxPicker(state: state)),
            if (slot != null && m != null) ...[
              const SizedBox(width: 20),
              Text(slot.on ? 'ON' : 'OFF',
                  style: TextStyle(fontWeight: FontWeight.w800, color: slot.on ? DC.ok : DC.bypass)),
              const SizedBox(width: 8),
              Switch(value: slot.on, activeTrackColor: DC.ok, onChanged: state.setSlotOn),
            ],
          ]),
          const SizedBox(height: 16),
          if (slot == null)
            Text('Slot vuoto. Scegli un effetto per aggiungerlo.', style: theme.textTheme.bodyMedium?.copyWith(color: DC.dim))
          else if (m == null)
            _UnknownModule(state: state, id: slot.fx)
          else ...[
            for (final p in m.params) _ParamRow(state: state, def: p, value: slot.params[p.key] ?? p.def, color: fxColor(m.color)),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: state.resetSlot,
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Valori di default'),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class _FxPicker extends StatelessWidget {
  const _FxPicker({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final c = state.catalog;
    final cur = state.slot?.fx;
    final known = cur == null || c.byId(cur) != null;
    return DropdownButtonFormField<String>(
      key: ValueKey('fx-${identityHashCode(state.song)}-${state.slotIndex}-$cur'),
      initialValue: known ? (cur ?? '') : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Effetto'),
      // nel campo chiuso solo pallino + nome: il resto sta nel menu aperto
      selectedItemBuilder: (context) => [
        const Align(alignment: Alignment.centerLeft, child: Text('NESSUNO', overflow: TextOverflow.ellipsis)),
        for (final m in c.modules)
          Row(children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: fxColor(m.color))),
            const SizedBox(width: 10),
            Flexible(child: Text(m.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
      ],
      items: [
        const DropdownMenuItem(value: '', child: Text('NESSUNO  ·  svuota lo slot', overflow: TextOverflow.ellipsis)),
        for (final m in c.modules)
          DropdownMenuItem(
            value: m.id,
            enabled: state.canUse(m.id),
            child: Row(children: [
              Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: fxColor(m.color))),
              const SizedBox(width: 10),
              Flexible(
                child: Text(m.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, color: state.canUse(m.id) ? null : DC.dark)),
              ),
              const SizedBox(width: 8),
              Text(m.id, style: const TextStyle(color: DC.dim, fontSize: 12)),
              const Spacer(),
              Text(
                cur == m.id ? 'attuale' : (state.canUse(m.id) ? 'CPU ${state.cpuWith(m.id)} %' : 'CPU insufficiente'),
                style: TextStyle(fontSize: 12, color: state.canUse(m.id) ? DC.dim : DC.warn),
              ),
            ]),
          ),
      ],
      onChanged: (v) => state.setSlotFx(v == null || v.isEmpty ? null : v),
    );
  }
}

class _UnknownModule extends StatelessWidget {
  const _UnknownModule({required this.state, required this.id});
  final AppState state;
  final String id;

  @override
  Widget build(BuildContext context) => Row(children: [
        const Icon(Icons.extension_off, color: DC.warn),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'L\'effetto "$id" non è nel catalogo di questo firmware (${state.catalogSource}). '
            'Lo slot resta nel file così com\'è, ma non si può modificare né inviare al pedale.',
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton(onPressed: () => state.setSlotFx(null), child: const Text('Svuota lo slot')),
      ]);
}

class _ParamRow extends StatelessWidget {
  const _ParamRow({required this.state, required this.def, required this.value, required this.color});
  final AppState state;
  final ParamDef def;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final Widget control;
    if (def.isChoice) {
      control = Align(
        alignment: Alignment.centerLeft,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (var k = 0; k < def.options!.length; k++) ButtonSegment(value: k, label: Text(def.options![k])),
          ],
          selected: {value.round()},
          onSelectionChanged: (s) => state.setParam(def.key, s.first.toDouble()),
        ),
      );
    } else {
      control = SliderTheme(
        data: SliderTheme.of(context).copyWith(activeTrackColor: color, thumbColor: color, inactiveTrackColor: DC.panel),
        child: Slider(
          min: def.min,
          max: def.max,
          divisions: def.steps <= 2000 ? def.steps : null,
          value: value.clamp(def.min, def.max),
          onChanged: (v) => state.setParam(def.key, v),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        SizedBox(
          width: 110,
          child: Text(def.name, style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        ),
        Expanded(child: control),
        if (!def.isChoice) ...[
          IconButton(
            tooltip: '− ${def.format(def.step)}',
            visualDensity: VisualDensity.compact,
            onPressed: () => state.setParam(def.key, value - def.step),
            icon: const Icon(Icons.chevron_left),
          ),
          SizedBox(
            width: 84,
            child: Text(def.formatWithUnit(value),
                textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 15)),
          ),
          IconButton(
            tooltip: '+ ${def.format(def.step)}',
            visualDensity: VisualDensity.compact,
            onPressed: () => state.setParam(def.key, value + def.step),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ]),
    );
  }
}
