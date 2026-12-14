import 'package:flutter/material.dart';

import '../model/catalog.dart';
import '../model/setlist.dart';
import 'display_painter.dart';

/// Campo di testo che segue un valore esterno (senza sovrascriverlo mentre l'utente scrive).
class SyncedField extends StatefulWidget {
  const SyncedField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.maxLength,
    this.width,
    this.keyboardType,
    this.onSubmitted,
    this.textAlign = TextAlign.start,
    this.suffix,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? label;
  final int? maxLength;
  final double? width;
  final TextInputType? keyboardType;
  final TextAlign textAlign;
  final String? suffix;

  @override
  State<SyncedField> createState() => _SyncedFieldState();
}

class _SyncedFieldState extends State<SyncedField> {
  late final _c = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) {
        widget.onSubmitted?.call(_c.text);
        if (_c.text != widget.value) _c.text = widget.value;
      }
    });
  }

  @override
  void didUpdateWidget(SyncedField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _c.text != widget.value) _c.text = widget.value;
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.width,
        child: TextField(
          controller: _c,
          focusNode: _focus,
          maxLength: widget.maxLength,
          keyboardType: widget.keyboardType,
          textAlign: widget.textAlign,
          decoration: InputDecoration(labelText: widget.label, counterText: '', suffixText: widget.suffix),
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
        ),
      );
}

/// Icona di uno slot come sul display: piena = ON, anello = OFF, puntino = vuoto.
class SlotIcon extends StatelessWidget {
  const SlotIcon({super.key, required this.slot, required this.catalog, this.size = 52, this.selected = false, this.bypassed = false});
  final Slot? slot;
  final Catalog catalog;
  final double size;
  final bool selected, bypassed;

  @override
  Widget build(BuildContext context) {
    final s = slot;
    final m = s == null ? null : catalog.byId(s.fx);
    final col = m == null ? DC.dim : fxColor(m.color);
    final active = s != null && s.on && m != null && !bypassed;
    final Widget inner;
    if (s == null) {
      inner = Container(
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: DC.dark, width: 2)),
        alignment: Alignment.center,
        child: Icon(Icons.add, size: size * 0.4, color: DC.dim),
      );
    } else {
      inner = Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? col : DC.panel,
          border: active ? null : Border.all(color: shade(col, s.on ? 0.55 : 0.75), width: 3),
        ),
        alignment: Alignment.center,
        child: Text(m?.abbr ?? '?',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: size * 0.24, color: active ? DC.black : DC.dim)),
      );
    }
    return Container(
      width: size + 10,
      height: size + 10,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 2),
      ),
      child: inner,
    );
  }
}

/// Barra della CPU stimata del preset.
class CpuBar extends StatelessWidget {
  const CpuBar({super.key, required this.cpu, required this.max});
  final int cpu, max;

  @override
  Widget build(BuildContext context) {
    final over = cpu > max;
    final col = over ? DC.bypass : (cpu > 85 ? DC.warn : DC.ok);
    return Row(children: [
      Text('CPU stimata', style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(width: 10),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: (cpu / max).clamp(0, 1), minHeight: 8, color: col, backgroundColor: DC.panel),
        ),
      ),
      const SizedBox(width: 10),
      SizedBox(
        width: 120,
        child: Text(over ? '$cpu % — oltre il $max %' : '$cpu % su $max %',
            style: TextStyle(color: col, fontWeight: FontWeight.w700, fontSize: 13)),
      ),
    ]);
  }
}
