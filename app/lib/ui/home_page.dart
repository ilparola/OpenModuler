// Finestra principale: barra dei comandi, setlist a sinistra, editor al centro, display a destra.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../model/setlist.dart';
import '../model/setlist_file.dart';
import 'display_painter.dart';
import 'preset_editor.dart';
import 'widgets.dart';

const _typeGroup = XTypeGroup(label: 'Setlist OpenModuler', extensions: [kSetlistExtension, 'json']);

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.state});
  final AppState state;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  AppState get s => widget.state;
  DisplayMode _mode = DisplayMode.live;

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFF5A1D1A) : null,
      behavior: SnackBarBehavior.floating,
      width: 520,
    ));
  }

  Future<bool> _confirmDiscard() async {
    if (!s.dirty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Modifiche non salvate'),
        content: Text('La setlist "${s.setlist.name}" ha modifiche non salvate. Vuoi scartarle?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Scarta le modifiche')),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _new() async {
    if (await _confirmDiscard()) s.newSetlist();
  }

  Future<void> _demo() async {
    if (await _confirmDiscard()) s.loadDemo();
  }

  Future<void> _open() async {
    if (!await _confirmDiscard()) return;
    final f = await openFile(acceptedTypeGroups: [_typeGroup]);
    if (f == null) return;
    try {
      await s.openFile(f.path);
      final p = s.setlist.problems(s.catalog);
      _snack(p.isEmpty ? 'Aperto ${s.fileName}.' : 'Aperto ${s.fileName}: ${p.length} avvisi (vedi a destra).');
    } on FormatException catch (e) {
      _snack('Impossibile aprire il file: ${e.message}', error: true);
    } on FileSystemException catch (e) {
      _snack('Impossibile leggere il file: ${e.message}', error: true);
    }
  }

  Future<void> _save({bool as = false}) async {
    var path = s.filePath;
    if (as || path == null) {
      final name = '${s.setlist.name.trim().isEmpty ? 'setlist' : s.setlist.name.trim()}.$kSetlistExtension';
      final loc = await getSaveLocation(acceptedTypeGroups: [_typeGroup], suggestedName: name);
      if (loc == null) return;
      path = loc.path;
      if (!path.contains('.')) path = '$path.$kSetlistExtension';
    }
    try {
      await s.saveFile(path);
      _snack('Salvato ${s.fileName}.');
    } on FileSystemException catch (e) {
      _snack('Impossibile salvare: ${e.message}', error: true);
    }
  }

  Future<void> _readPedal() async {
    if (await _confirmDiscard()) await s.readFromPedal();
  }

  @override
  Widget build(BuildContext context) {
    final mac = Platform.isMacOS;
    SingleActivator key(LogicalKeyboardKey k, {bool shift = false}) =>
        SingleActivator(k, meta: mac, control: !mac, shift: shift);
    return CallbackShortcuts(
      bindings: {
        key(LogicalKeyboardKey.keyS): () => _save(),
        key(LogicalKeyboardKey.keyS, shift: true): () => _save(as: true),
        key(LogicalKeyboardKey.keyO): _open,
        key(LogicalKeyboardKey.keyN): _new,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) => Scaffold(
            body: Column(children: [
              _toolbar(context),
              const Divider(height: 1),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: 300, child: _SongList(state: s)),
                  const VerticalDivider(width: 1),
                  Expanded(child: PresetEditor(state: s)),
                  const VerticalDivider(width: 1),
                  SizedBox(width: 330, child: _preview(context)),
                ]),
              ),
              _statusBar(context),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // finestra stretta: pulsanti solo icona (il testo resta nel suggerimento)
    _compact = MediaQuery.sizeOf(context).width < 1500;
    return Container(
      color: const Color(0xFF111316),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Text('OpenModuler', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(width: 12),
        Flexible(
          child: Text('${s.fileName}${s.dirty ? '  ●' : ''}',
              overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(color: s.dirty ? DC.warn : DC.dim)),
        ),
        const SizedBox(width: 16),
        _tb(Icons.note_add_outlined, 'Nuova', _new),
        _tb(Icons.folder_open, 'Apri…', _open),
        _tb(Icons.save_outlined, 'Salva', () => _save()),
        _tb(Icons.save_as_outlined, 'Salva come…', () => _save(as: true)),
        _tb(Icons.auto_awesome_outlined, 'Esempio', _demo),
        const Spacer(),
        if (!s.connected)
          Tooltip(
            message: 'Il firmware non ha ancora l\'USB MIDI: per ora l\'app parla con un pedale simulato in memoria.',
            child: FilledButton.tonalIcon(
              onPressed: s.busy ? null : s.connectSimulated,
              icon: const Icon(Icons.usb),
              label: const Text('Connetti pedale simulato'),
            ),
          )
        else ...[
          _tb(Icons.download, 'Leggi dal pedale', s.busy ? null : _readPedal),
          _tb(Icons.upload, 'Invia al pedale', s.busy ? null : s.sendToPedal),
          _tb(Icons.play_arrow, 'Suona questo brano', s.busy ? null : s.playOnPedal),
          const SizedBox(width: 4),
          _tb(Icons.usb_off, 'Disconnetti', s.busy ? null : s.disconnect),
        ],
      ]),
    );
  }

  bool _compact = false;

  Widget _tb(IconData icon, String label, VoidCallback? onPressed) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: _compact
            ? IconButton(tooltip: label, onPressed: onPressed, icon: Icon(icon, size: 20))
            : TextButton.icon(onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label)),
      );

  Widget _preview(BuildContext context) {
    final problems = s.setlist.problems(s.catalog);
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Center(
        child: SegmentedButton<DisplayMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: DisplayMode.live, label: Text('LIVE')),
            ButtonSegment(value: DisplayMode.banco, label: Text('BANCO')),
          ],
          selected: {_mode},
          onSelectionChanged: (v) => setState(() => _mode = v.first),
        ),
      ),
      const SizedBox(height: 16),
      Center(
        child: RoundDisplay(
          state: DisplayState(
            catalog: s.catalog,
            song: s.song,
            songIndex: s.songIndex,
            songCount: s.setlist.songs.length,
            mode: _mode,
            sel: s.slotIndex ?? s.song.slots.length,
            dirty: false,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text('Anteprima del display tondo 240×240, come sul pedale.',
          textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: DC.dim)),
      const SizedBox(height: 20),
      Text('Controllo della setlist', style: t.labelLarge),
      const SizedBox(height: 6),
      if (problems.isEmpty)
        const Row(children: [
          Icon(Icons.check_circle, color: DC.ok, size: 18),
          SizedBox(width: 8),
          Text('Pronta per il pedale.'),
        ])
      else
        for (final p in problems)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.warning_amber, color: DC.warn, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(p, style: t.bodySmall)),
            ]),
          ),
      const SizedBox(height: 20),
      Text('Catalogo effetti', style: t.labelLarge),
      const SizedBox(height: 6),
      Text('${s.catalog.modules.length} moduli, da: ${s.catalogSource}.', style: t.bodySmall?.copyWith(color: DC.dim)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final m in s.catalog.modules)
          Chip(
            visualDensity: VisualDensity.compact,
            avatar: CircleAvatar(backgroundColor: fxColor(m.color), radius: 6),
            label: Text('${m.name} · ${m.cost} %', style: const TextStyle(fontSize: 12)),
          ),
      ]),
    ]);
  }

  Widget _statusBar(BuildContext context) {
    final msg = s.pedalStatus ??
        (s.connected ? 'Pedale connesso.' : 'Nessun pedale connesso. Il catalogo effetti viene dal firmware incluso nell\'app.');
    return Container(
      color: const Color(0xFF111316),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(children: [
        if (s.busy) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        if (s.busy) const SizedBox(width: 10),
        Icon(s.connected ? Icons.usb : Icons.usb_off, size: 16, color: s.connected ? DC.ok : DC.dim),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(fontSize: 12, color: DC.dim), overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

class _SongList extends StatelessWidget {
  const _SongList({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final sl = state.setlist;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: SyncedField(
          key: ValueKey('setlist-${identityHashCode(sl)}'),
          label: 'Nome della setlist',
          value: sl.name,
          maxLength: Limits.maxSetlistName,
          onChanged: state.setSetlistName,
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text('${sl.songs.length} brani · trascina per riordinare',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: DC.dim)),
      ),
      const SizedBox(height: 6),
      Expanded(
        child: ReorderableListView.builder(
          buildDefaultDragHandles: false,
          itemCount: sl.songs.length,
          onReorder: state.moveSong,
          itemBuilder: (context, i) {
            final song = sl.songs[i];
            final cpu = song.cpu(state.catalog);
            final bad = cpu > state.catalog.cpuMax || song.slots.any((x) => x != null && state.catalog.byId(x.fx) == null);
            final sel = i == state.songIndex;
            return Material(
              key: ObjectKey(song),
              color: sel ? const Color(0xFF1F2630) : Colors.transparent,
              child: ListTile(
                dense: true,
                onTap: () => state.selectSong(i),
                leading: SizedBox(
                  width: 30,
                  child: Text((i + 1).toString().padLeft(2, '0'),
                      style: TextStyle(fontWeight: FontWeight.w800, color: sel ? Colors.white : DC.dim)),
                ),
                title: Text(song.title.isEmpty ? '(senza titolo)' : song.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Row(children: [
                  Text('${song.bpm} BPM · CPU $cpu %', style: TextStyle(fontSize: 11, color: bad ? DC.warn : DC.dim)),
                  const SizedBox(width: 6),
                  for (final x in song.slots)
                    if (x != null)
                      Container(
                        margin: const EdgeInsets.only(right: 2),
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: x.on ? fxColor(state.catalog.byId(x.fx)?.color ?? 0x8A8F98) : null,
                          border: Border.all(color: fxColor(state.catalog.byId(x.fx)?.color ?? 0x8A8F98)),
                        ),
                      ),
                ]),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (state.pedalSong == i) const Tooltip(message: 'Brano attuale sul pedale', child: Icon(Icons.play_arrow, size: 16, color: DC.ok)),
                  if (bad) const Icon(Icons.warning_amber, size: 16, color: DC.warn),
                  ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_indicator, color: DC.dark)),
                ]),
              ),
            );
          },
        ),
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          IconButton(tooltip: 'Nuovo brano dopo questo', onPressed: state.canAddSong ? state.addSong : null, icon: const Icon(Icons.add)),
          IconButton(tooltip: 'Duplica il brano', onPressed: state.canAddSong ? state.duplicateSong : null, icon: const Icon(Icons.copy)),
          IconButton(
            tooltip: 'Elimina il brano',
            onPressed: sl.songs.length > 1 ? state.deleteSong : null,
            icon: const Icon(Icons.delete_outline),
          ),
        ]),
      ),
    ]);
  }
}
