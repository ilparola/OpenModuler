// Finestra principale: barra dei comandi, setlist a sinistra, editor al centro, display a destra.
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../model/library.dart';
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
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // alla chiusura: scrive il file e salva sul pedale le ultime modifiche
    _life = AppLifecycleListener(onExitRequested: () async {
      await s.flushSave();
      await s.flushPedal();
      return AppExitResponse.exit;
    });
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? const Color(0xFF5A1D1A) : null,
      behavior: SnackBarBehavior.floating,
      width: 560,
    ));
  }

  Future<void> _import() async {
    final f = await openFile(acceptedTypeGroups: [_typeGroup]);
    if (f == null) return;
    try {
      await s.importFile(f.path);
      final p = s.setlist.problems(s.catalog);
      _snack(p.isEmpty ? 'Importata "${s.setlist.name}" nella libreria.' : 'Importata "${s.setlist.name}": ${p.length} avvisi (vedi a destra).');
    } on FormatException catch (e) {
      _snack('Impossibile importare il file: ${e.message}', error: true);
    } on FileSystemException catch (e) {
      _snack('Impossibile leggere il file: ${e.message}', error: true);
    }
  }

  Future<void> _export() async {
    final name = '${s.setlist.name.trim().isEmpty ? 'setlist' : s.setlist.name.trim()}.$kSetlistExtension';
    final loc = await getSaveLocation(acceptedTypeGroups: [_typeGroup], suggestedName: name);
    if (loc == null) return;
    var path = loc.path;
    if (!path.contains('.')) path = '$path.$kSetlistExtension';
    try {
      await s.exportFile(path);
      _snack('Esportata in ${path.split(Platform.pathSeparator).last}.');
    } on FileSystemException catch (e) {
      _snack('Impossibile esportare: ${e.message}', error: true);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Eliminare "${s.setlist.name}"?'),
        content: const Text('La setlist viene tolta dalla libreria (il file viene cancellato). Il pedale non cambia.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Elimina')),
        ],
      ),
    );
    if (ok == true) await s.deleteCurrent();
  }

  /// Carica sul pedale la setlist aperta, dopo aver chiesto conferma: sovrascrive quella che c'è.
  Future<void> _loadOntoPedal() async {
    final p = s.pedalSetlist;
    if (p == null) return;
    final problems = s.setlist.problems(s.catalog);
    if (problems.isNotEmpty) {
      _snack('"${s.setlist.name}" ha ${problems.length} problemi da sistemare prima (vedi a destra).', error: true);
      return;
    }
    final inLibrary = s.pedalLibraryPath != null;
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Caricare "${s.setlist.name}" sul pedale?'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Sul pedale c\'è "${p.name}" (${p.songs.length} brani): verrà sostituita da "${s.setlist.name}" '
                '(${s.setlist.songs.length} brani), salvata nella memoria del pedale.'),
            const SizedBox(height: 12),
            if (inLibrary)
              const Row(children: [
                Icon(Icons.check_circle, color: DC.ok, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('Quella del pedale è già nella tua libreria.')),
              ])
            else
              const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber, color: DC.warn, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('Quella del pedale non è nella tua libreria: se la vuoi tenere, salvane una copia.')),
              ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annulla')),
          if (!inLibrary) TextButton(onPressed: () => Navigator.pop(c, 'copy'), child: const Text('Salva una copia e carica')),
          FilledButton(onPressed: () => Navigator.pop(c, 'load'), child: const Text('Carica sul pedale')),
        ],
      ),
    );
    if (choice == null) return;
    if (choice == 'copy') await s.savePedalCopy();
    if (await s.loadOntoPedal()) {
      _snack('Sul pedale ora c\'è "${s.setlist.name}". Le modifiche arrivano dal vivo.');
    } else {
      _snack(s.pedalStatus ?? 'Caricamento non riuscito.', error: true);
    }
  }

  void _showLog() {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Log del pedale'),
        content: SizedBox(
          width: 640,
          height: 420,
          child: s.pedalLog.isEmpty
              ? const Center(child: Text('Nessuna riga ricevuta.'))
              : ListView(reverse: true, children: [
                  for (final l in s.pedalLog.reversed)
                    SelectableText(l, style: const TextStyle(fontFamily: 'Menlo', fontSize: 11, color: DC.dim)),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Chiudi'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mac = Platform.isMacOS;
    SingleActivator key(LogicalKeyboardKey k, {bool shift = false}) =>
        SingleActivator(k, meta: mac, control: !mac, shift: shift);
    return CallbackShortcuts(
      bindings: {
        key(LogicalKeyboardKey.keyS): () {
          s.flushSave();
          s.flushPedal();
        },
        key(LogicalKeyboardKey.keyO): _import,
        key(LogicalKeyboardKey.keyE): _export,
        key(LogicalKeyboardKey.keyN): s.newSetlist,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) => Scaffold(
            body: Column(children: [
              _toolbar(context),
              const Divider(height: 1),
              if (s.connected && !s.linked && !s.busy) _otherSetlistBanner(context),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    width: 300,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _LibraryPanel(state: s, onImport: _import, onExport: _export, onDelete: _delete),
                      const Divider(height: 1),
                      Expanded(child: _SongList(state: s)),
                    ]),
                  ),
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
    return Container(
      color: const Color(0xFF111316),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.asset('assets/brand/icon.png', width: 30, height: 30)),
        const SizedBox(width: 10),
        Text('OpenModuler', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            '${s.setlist.name}  ·  ${s.dirty ? 'salvataggio…' : 'salvata'}',
            overflow: TextOverflow.ellipsis,
            style: t.bodyMedium?.copyWith(color: DC.dim),
          ),
        ),
        const Spacer(),
        ..._pedalButtons(context),
      ]),
    );
  }

  List<Widget> _pedalButtons(BuildContext context) {
    if (!s.connected) {
      return [
        FilledButton.tonalIcon(
          onPressed: s.busy ? null : () => s.connect(),
          icon: const Icon(Icons.usb),
          label: const Text('Connetti il pedale'),
        ),
        PopupMenuButton<String>(
          tooltip: 'Altre connessioni',
          enabled: !s.busy,
          icon: const Icon(Icons.more_vert),
          itemBuilder: (_) => [
            for (final p in s.ports())
              PopupMenuItem(
                value: p.name,
                child: ListTile(
                  dense: true,
                  leading: Icon(p.isDaisy ? Icons.usb : Icons.cable, color: p.isDaisy ? DC.ok : DC.dim),
                  title: Text(p.name.split('/').last),
                  subtitle: Text(p.description, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: '',
              child: ListTile(dense: true, leading: Icon(Icons.memory), title: Text('Pedale simulato (senza hardware)')),
            ),
          ],
          onSelected: (v) => v.isEmpty ? s.connectSimulated() : s.connect(port: v),
        ),
      ];
    }
    final live = s.linked;
    return [
      Tooltip(
        message: live
            ? 'Sul pedale c\'è questa setlist: le modifiche si sentono subito e vengono salvate anche là.'
            : 'Sul pedale c\'è un\'altra setlist: le modifiche restano qui.',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: live ? DC.ok : DC.warn),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.circle, size: 10, color: live ? DC.ok : DC.warn),
            const SizedBox(width: 6),
            Text(
              live ? (s.syncing ? 'Dal vivo · salvo sul pedale…' : 'Dal vivo') : 'Pedale: altra setlist',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ]),
        ),
      ),
      const SizedBox(width: 10),
      if (!live)
        FilledButton.icon(
          onPressed: s.busy ? null : _loadOntoPedal,
          icon: const Icon(Icons.upload),
          label: const Text('Carica sul pedale'),
        ),
      const SizedBox(width: 4),
      IconButton(tooltip: 'Disconnetti (${s.pedalName})', onPressed: s.busy ? null : () => s.disconnect(), icon: const Icon(Icons.usb_off)),
    ];
  }

  Widget _otherSetlistBanner(BuildContext context) {
    final p = s.pedalSetlist!;
    final libName = s.pedalLibraryPath == null
        ? null
        : s.entries.where((e) => e.path == s.pedalLibraryPath).map((e) => e.name).firstOrNull;
    return Container(
      color: const Color(0xFF2A2210),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        const Icon(Icons.info_outline, color: DC.warn, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Sul pedale c\'è "${p.name}" (${p.songs.length} brani)'
            '${libName == null ? ', che non è nella libreria' : (libName == p.name ? '' : ', che nella libreria è "$libName"')}. '
            'Le modifiche a "${s.setlist.name}" restano qui finché non la carichi sul pedale.',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(width: 10),
        if (s.pedalLibraryPath != null)
          TextButton(onPressed: () => s.openEntry(s.pedalLibraryPath!), child: Text('Apri "$libName"'))
        else
          TextButton(onPressed: s.importFromPedal, child: const Text('Importa quella del pedale')),
        const SizedBox(width: 6),
        FilledButton.icon(
          onPressed: _loadOntoPedal,
          icon: const Icon(Icons.upload, size: 18),
          label: Text('Carica "${s.setlist.name}"'),
        ),
      ]),
    );
  }

  Widget _preview(BuildContext context) {
    final problems = s.setlist.problems(s.catalog);
    final t = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(20), children: [
      if (s.hasMaster) ...[
        _MasterVolume(state: s),
        const SizedBox(height: 16),
      ],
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
            dirty: s.linked && (s.pedalState?.dirty ?? false),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(s.linked ? 'Il display del pedale, dal vivo.' : 'Anteprima del display tondo 240×240, come sul pedale.',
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
        (s.connected
            ? 'Pedale connesso (${s.pedalName}).'
            : 'Nessun pedale connesso: collegalo con il cavo USB, l\'app lo trova da sola.');
    return Container(
      color: const Color(0xFF111316),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(children: [
        if (s.busy) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        if (s.busy) const SizedBox(width: 10),
        Icon(s.connected ? Icons.usb : Icons.usb_off, size: 16, color: s.connected ? DC.ok : DC.dim),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(fontSize: 12, color: DC.dim), overflow: TextOverflow.ellipsis)),
        if (s.library != null)
          Tooltip(
            message: 'Cartella della libreria: ${s.library!.dir.path}',
            child: Text(_short(s.library!.dir.path), style: const TextStyle(fontSize: 11, color: DC.dark)),
          ),
        TextButton(onPressed: _showLog, child: const Text('Log del pedale', style: TextStyle(fontSize: 12))),
      ]),
    );
  }
}

/// Volume generale del pedale (come l'encoder in LIVE): da −30 a +12 dB, 1 dB a scatto.
class _MasterVolume extends StatelessWidget {
  const _MasterVolume({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final db = state.masterDb;
    final t = db == 0 ? '0 dB' : '${db > 0 ? '+' : '−'}${db.abs()} dB';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text('Volume generale', style: Theme.of(context).textTheme.labelLarge),
        const Spacer(),
        Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: db > 0 ? DC.warn : DC.ok)),
        IconButton(
          tooltip: 'Riporta a 0 dB',
          visualDensity: VisualDensity.compact,
          onPressed: db == 0 ? null : () => state.setMaster(0),
          icon: const Icon(Icons.restart_alt, size: 18),
        ),
      ]),
      Slider(
        min: state.masterMin.toDouble(),
        max: state.masterMax.toDouble(),
        divisions: state.masterMax - state.masterMin,
        value: db.clamp(state.masterMin, state.masterMax).toDouble(),
        activeColor: db > 0 ? DC.warn : DC.ok,
        onChanged: (v) => state.setMaster(v.round()),
      ),
      Text('Come girare l\'encoder in LIVE. Non fa parte dei preset.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: DC.dim)),
    ]);
  }
}

/// "/Users/andrea/Documents/OpenModuler/Setlist" → "~/Documents/OpenModuler/Setlist"
String _short(String path) {
  final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  if (home != null && path.startsWith(home)) path = '~${path.substring(home.length)}';
  return path.length > 48 ? '…${path.substring(path.length - 47)}' : path;
}

/// La libreria: le setlist salvate (una per band, per le prove...). Quella aperta è evidenziata,
/// quella che c'è sul pedale ha l'icona USB.
class _LibraryPanel extends StatelessWidget {
  const _LibraryPanel({required this.state, required this.onImport, required this.onExport, required this.onDelete});
  final AppState state;
  final VoidCallback onImport, onExport, onDelete;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final entries = state.entries;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 2),
        child: Row(children: [
          Expanded(child: Text('LE MIE SETLIST', style: t.labelSmall?.copyWith(color: DC.dim, letterSpacing: 1.2))),
          IconButton(tooltip: 'Nuova setlist', visualDensity: VisualDensity.compact, onPressed: state.newSetlist, icon: const Icon(Icons.add, size: 20)),
          IconButton(tooltip: 'Duplica', visualDensity: VisualDensity.compact, onPressed: state.duplicateSetlist, icon: const Icon(Icons.copy, size: 18)),
          PopupMenuButton<String>(
            tooltip: 'Altro',
            icon: const Icon(Icons.more_vert, size: 20),
            onSelected: (v) => switch (v) {
              'import' => onImport(),
              'export' => onExport(),
              'demo' => state.newFromDemo(),
              'delete' => onDelete(),
              _ => null,
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'import', child: ListTile(dense: true, leading: Icon(Icons.file_open_outlined), title: Text('Importa un file…'))),
              PopupMenuItem(value: 'export', child: ListTile(dense: true, leading: Icon(Icons.ios_share), title: Text('Esporta in un file…'))),
              PopupMenuItem(value: 'demo', child: ListTile(dense: true, leading: Icon(Icons.auto_awesome_outlined), title: Text('Nuova dall\'esempio'))),
              PopupMenuDivider(),
              PopupMenuItem(value: 'delete', child: ListTile(dense: true, leading: Icon(Icons.delete_outline), title: Text('Elimina questa setlist…'))),
            ],
          ),
        ]),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 176),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 6), children: [
          if (entries.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text('Nessuna setlist salvata.', style: TextStyle(color: DC.dim))),
          for (final e in entries)
            _entry(e, selected: e.path == state.filePath, onPedal: e.path == state.pedalLibraryPath),
        ]),
      ),
    ]);
  }

  Widget _entry(LibraryEntry e, {required bool selected, required bool onPedal}) => Material(
        color: selected ? const Color(0xFF1F2630) : Colors.transparent,
        child: ListTile(
          dense: true,
          visualDensity: const VisualDensity(vertical: -3),
          onTap: selected || e.error != null ? null : () => state.openEntry(e.path),
          leading: Icon(selected ? Icons.folder_open : Icons.folder_outlined, size: 18, color: selected ? Colors.white : DC.dim),
          title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(e.error != null ? 'file illeggibile' : '${e.songs} brani', style: const TextStyle(fontSize: 11, color: DC.dim)),
          trailing: onPedal
              ? Tooltip(
                  message: state.linked && selected ? 'Sul pedale, dal vivo' : 'È quella che c\'è sul pedale',
                  child: const Icon(Icons.usb, size: 16, color: DC.ok),
                )
              : null,
        ),
      );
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
