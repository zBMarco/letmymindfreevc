import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../quick_date.dart';
import '../services/reminders.dart';
import '../store.dart';
import 'pages_tasks.dart';
import 'theme.dart';

Future<void> showTaskSheet(BuildContext context, AppStore store, {Task? edit}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x80020310),
    builder: (_) => _TaskSheet(store: store, edit: edit),
  );
}

class _TaskSheet extends StatefulWidget {
  final AppStore store;
  final Task? edit;
  const _TaskSheet({required this.store, this.edit});
  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  late final title = TextEditingController(text: widget.edit?.title ?? '');
  late final notes = TextEditingController(text: widget.edit?.notes ?? '');
  late String? catId = widget.edit?.catId ?? (widget.store.lastCat != null && widget.store.cats.containsKey(widget.store.lastCat) ? widget.store.lastCat : null);
  late int size = widget.edit?.size ?? 2;
  late bool hasDue = widget.edit?.due != null;
  late DateTime due = widget.edit?.due != null ? DateTime.fromMillisecondsSinceEpoch(widget.edit!.due!) : _defaultDue();
  late Repeat repeat = widget.edit?.repeat ?? Repeat.none;
  late bool remind = widget.edit?.remind ?? true;
  String? error;

  /// Quick capture: a date written in the title ("pagar la luz mañana 5pm").
  QuickDate? detected;
  bool ignoreDetected = false;
  bool dueTouched = false; // you set the date yourself, so the text no longer drives it
  bool autoDue = false; // the date toggle was turned on by the text

  @override
  void initState() {
    super.initState();
    if (widget.edit == null) title.addListener(_detect);
  }

  void _detect() {
    final q = parseQuickDate(title.text);
    if (q?.due == detected?.due && q?.title == detected?.title) return;
    setState(() {
      detected = q;
      if (ignoreDetected || dueTouched) return;
      if (q != null) {
        hasDue = true;
        due = q.due;
        autoDue = true;
      } else if (autoDue) {
        hasDue = false;
        due = _defaultDue();
        autoDue = false;
      }
    });
  }

  void _ignoreDetected() {
    _tap();
    setState(() {
      ignoreDetected = true;
      if (autoDue && !dueTouched) {
        hasDue = false;
        due = _defaultDue();
      }
      autoDue = false;
    });
  }

  bool get _usingDetected => detected != null && !ignoreDetected && detected!.title.isNotEmpty;

  static DateTime _defaultDue() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + 1, 10);
  }

  @override
  void dispose() {
    title.dispose();
    notes.dispose();
    super.dispose();
  }

  void _tap() {
    if (widget.store.haptics) HapticFeedback.selectionClick();
  }

  void _save() {
    final text = _usingDetected ? detected!.title : title.text.trim();
    if (text.isEmpty) {
      setState(() => error = 'Escribe qué tienes que hacer.');
      return;
    }
    final s = widget.store;
    if (widget.edit != null) {
      s.updateTask(widget.edit!.id, title: text, catId: catId, size: size, due: hasDue ? due.millisecondsSinceEpoch : null, repeat: repeat, notes: notes.text, remind: remind);
    } else {
      final t = s.addTask(title: text, catId: catId, size: size, due: hasDue ? due.millisecondsSinceEpoch : null, repeat: repeat, notes: notes.text, remind: remind);
      // On the web, the iPhone Calendar is what sends the reminders; hand it the event
      // while we're still inside the tap (Safari only allows it then).
      if (kIsWeb && hasDue && remind) Reminders.instance.addToCalendar(t);
      if (s.haptics) HapticFeedback.lightImpact();
    }
    Navigator.of(context).pop();
  }

  Future<void> _pickDate() async {
    var picked = due;
    await showCupertinoModalPopup(
      context: context,
      builder: (ctx) => Container(
        height: 320,
        padding: const EdgeInsets.only(top: 8),
        decoration: const BoxDecoration(color: Color(0xFF0C0E1C), borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        child: SafeArea(
          top: false,
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              CupertinoButton(child: Text('Listo', style: sans(16, w: FontWeight.w600, color: Theme.of(context).colorScheme.primary)), onPressed: () => Navigator.of(ctx).pop()),
            ]),
            Expanded(
              child: CupertinoTheme(
                data: const CupertinoThemeData(brightness: Brightness.dark),
                child: CupertinoDatePicker(
                  initialDateTime: due,
                  minimumDate: DateTime.now().subtract(const Duration(days: 1)),
                  use24hFormat: true,
                  onDateTimeChanged: (d) => picked = d,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
    setState(() {
      if (picked != due) dueTouched = true;
      due = picked;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.store.sortedCats;
    final pct = widget.store.pctOf(size.toDouble());
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .9),
            decoration: const BoxDecoration(
              color: Color(0xE00A0C1A),
              border: Border(top: BorderSide(color: C.line2)),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(18, 10, 18, 22 + MediaQuery.of(context).padding.bottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: C.line2, borderRadius: BorderRadius.circular(99)))),
                const SizedBox(height: 12),
                Text(widget.edit != null ? 'Editar tarea' : '¿Qué te pesa?', style: serif(30, height: 1.1)),
                const SizedBox(height: 14),
                GlassField(controller: title, hint: widget.edit == null ? 'Ej. Pagar la tarjeta mañana 5pm' : 'Ej. Pagar la tarjeta', onSubmit: (_) => _save()),
                if (_usingDetected)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line2)),
                      child: Row(children: [
                        Icon(Icons.event_available_rounded, size: 18, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text.rich(
                            TextSpan(children: [
                              TextSpan(text: dueTouched ? 'Fecha: ' : 'Vence ', style: sans(14, color: C.muted)),
                              TextSpan(text: describeDue(due), style: sans(14, w: FontWeight.w700)),
                              TextSpan(text: '. Se guarda como “${detected!.title}”.', style: sans(14, color: C.muted)),
                            ]),
                          ),
                        ),
                        IconButton(
                          tooltip: 'No es una fecha',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close_rounded, size: 18, color: C.faint),
                          onPressed: _ignoreDetected,
                        ),
                      ]),
                    ),
                  ),
                if (error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(error!, style: sans(13, color: C.hot))),
                const SizedBox(height: 18),
                Text('Tipo', style: label()),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Chip2('Sin tipo', on: catId == null, onTap: () {
                    _tap();
                    setState(() => catId = null);
                  }),
                  for (final c in cats)
                    Chip2(c.name, on: catId == c.id, dot: Color(c.color), onTap: () {
                      _tap();
                      setState(() => catId = c.id);
                    }),
                ]),
                if (cats.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Crea tipos en la pestaña Tipos para agruparlas.', style: sans(13, color: C.faint))),
                const SizedBox(height: 18),
                Text('Cuánto te pesa', style: label()),
                const SizedBox(height: 8),
                Row(children: [
                  for (var w = 1; w <= 5; w++) ...[
                    if (w > 1) const SizedBox(width: 8),
                    Expanded(
                      child: _PickBox(
                        on: size == w,
                        weight: w,
                        bottom: sizeNames[w],
                        onTap: () {
                          _tap();
                          setState(() => size = w);
                        },
                      ),
                    ),
                  ],
                ]),
                const SizedBox(height: 8),
                Text('${sizeHints[size]}. Suma $pct% de carga a tu estrella.', style: sans(14, color: C.muted, height: 1.35)),
                const SizedBox(height: 18),
                _Opt(children: [
                  Row(children: [
                    Expanded(child: Text('Fecha límite', style: sans(16, w: FontWeight.w500))),
                    Toggle(value: hasDue, onChanged: (v) {
                      _tap();
                      setState(() {
                        hasDue = v;
                        dueTouched = true;
                      });
                    }),
                  ]),
                  if (hasDue) ...[
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: _pickDate,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line2)),
                        child: Row(children: [
                          const Icon(Icons.event_rounded, size: 18, color: C.muted),
                          const SizedBox(width: 10),
                          Text(fmtWhen(due.millisecondsSinceEpoch), style: nums(16, w: FontWeight.w500)),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(child: Text('Recordarme', style: sans(15))),
                      Toggle(value: remind, onChanged: (v) {
                        _tap();
                        setState(() => remind = v);
                      }),
                    ]),
                    Text(kIsWeb ? 'Al agregarla se abre tu Calendario: acepta el evento y el iPhone te avisa 1 día, 3 h, 1 h y 30 min antes, y al vencer. Si se vence, pesa el doble.' : 'Notificaciones 1 día, 3 h, 1 h y 30 min antes, y al vencer. Si se vence, pesa el doble.', style: sans(13, color: C.faint, height: 1.4)),
                  ],
                ]),
                const SizedBox(height: 12),
                _Opt(children: [
                  Text('Repetir', style: sans(16, w: FontWeight.w500)),
                  const SizedBox(height: 10),
                  Row(children: [
                    for (final r in Repeat.values) ...[
                      if (r != Repeat.none) const SizedBox(width: 8),
                      Expanded(
                        child: _PickBox(
                          on: repeat == r,
                          bottom: repeatNames[r]!,
                          onTap: () {
                            _tap();
                            setState(() => repeat = r);
                          },
                        ),
                      ),
                    ],
                  ]),
                ]),
                const SizedBox(height: 18),
                Text('Notas (opcional)', style: label()),
                const SizedBox(height: 8),
                GlassField(controller: notes, hint: 'Números, links, detalles', lines: 3),
                const SizedBox(height: 20),
                SizedBox(width: double.infinity, child: Center(child: Pill(widget.edit != null ? 'Guardar cambios' : 'Anotar', primary: true, icon: widget.edit != null ? null : Icons.add_rounded, onTap: _save))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Opt extends StatelessWidget {
  final List<Widget> children;
  const _Opt({required this.children});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );
}

/// One choice in a row of choices. With [weight], it shows a circle as big as the task's
/// check circle in the list, so the size you pick here is the size you see there.
class _PickBox extends StatelessWidget {
  final bool on;
  final int? weight;
  final String bottom;
  final VoidCallback onTap;
  const _PickBox({required this.on, this.weight, required this.bottom, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final w = weight;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: on ? C.text : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? C.text : C.line2),
          ),
          child: Column(children: [
            if (w != null) ...[
              SizedBox(
                height: 42,
                child: Center(
                  child: Container(
                    width: 20.0 + 5.5 * (w - 1),
                    height: 20.0 + 5.5 * (w - 1),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? C.ink : C.text.withValues(alpha: .45), width: 1.5)),
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
            FittedBox(child: Text(bottom, style: sans(12.5, w: FontWeight.w500, color: on ? C.ink : C.muted))),
          ]),
        ),
      ),
    );
  }
}
