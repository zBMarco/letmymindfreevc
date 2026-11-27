import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../services/reminders.dart';
import '../store.dart';
import 'pages_types.dart';
import 'theme.dart';

const _bottomPad = 170.0;

class TasksPage extends StatefulWidget {
  final AppStore store;
  final void Function(Task) onEdit;
  final VoidCallback onAdd;
  const TasksPage({super.key, required this.store, required this.onEdit, required this.onAdd});
  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  String? filter;
  String? openId;
  bool showLater = false;
  AppStore get store => widget.store;

  void _delete(Task t) {
    final removed = store.delete(t.id);
    if (openId == t.id) openId = null;
    if (removed == null) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).padding.bottom + 90),
        backgroundColor: const Color(0xF00C0E1C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: C.line2)),
        content: Text('Tarea borrada.', style: sans(15)),
        action: SnackBarAction(label: 'Deshacer', textColor: const Color(0xFFFFD58A), onPressed: () => store.restore(removed)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    if (filter != null && !store.cats.containsKey(filter)) filter = null;
    final pending = store.pending(filter: filter);
    final cats = store.sortedCats;
    final all = store.tasks.values;
    final nebula = store.star.phase == Phase.nebula;
    final upcoming = store.upcoming;
    final doneToday = store.doneToday;

    final children = <Widget>[
      if (nebula) HopeBanner(store: store),
      if (kIsWeb && store.needsBackup) _BackupNudge(store: store),
      if (cats.isNotEmpty)
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            Chip2('Todas', on: filter == null, count: '${all.where((t) => t.isVisible).length}', onTap: () => setState(() => filter = null)),
            for (final c in cats) ...[
              const SizedBox(width: 8),
              Chip2(c.name, on: filter == c.id, dot: Color(c.color), count: '${all.where((t) => t.isVisible && t.catId == c.id).length}', onTap: () => setState(() => filter = c.id)),
            ],
          ]),
        ),
      if (pending.isNotEmpty) ...[
        _Group(children: [
          for (final t in pending)
            TaskCard(
              key: ValueKey(t.id),
              task: t,
              store: store,
              open: openId == t.id,
              onToggle: () => setState(() => openId = openId == t.id ? null : t.id),
              onEdit: () => widget.onEdit(t),
              onDelete: () => _delete(t),
            ),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text('Desliza a la derecha para completar y a la izquierda para borrar. Toca una tarea para ver sus pasos y notas.',
              style: sans(13, color: C.faint, height: 1.4)),
        ),
      ] else if (all.isEmpty)
        _Empty(
          title: '¿Qué le está pesando a tu estrella?',
          body: 'Anota lo que te estresa, una cosa a la vez. Cada tarea suma carga a tu estrella; al terminarla, la estrella se calma.',
          action: Pill('Anotar la primera', primary: true, onTap: widget.onAdd),
        )
      else if (all.any((t) => t.isVisible))
        const _Empty(title: 'Nada pendiente en este tipo.', body: 'Cambia de filtro o anota algo nuevo.')
      else
        const _Empty(title: 'Lista limpia. Tu estrella está en calma.', body: 'Si aparece algo nuevo, anótalo y suéltalo.'),
      if (upcoming.isNotEmpty) ...[
        Semantics(
          button: true,
          child: GestureDetector(
            onTap: () => setState(() => showLater = !showLater),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Row(children: [
                Expanded(child: Text('Repetitivas que vienen (${upcoming.length})', style: label())),
                Text(showLater ? 'Ocultar' : 'Ver', style: sans(14, w: FontWeight.w500, color: C.muted)),
              ]),
            ),
          ),
        ),
        if (showLater)
          _Group(children: [
            for (final t in upcoming)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  Expanded(child: Text(t.title, style: sans(15, color: C.muted))),
                  Text('aparece ${fmtDay(t.showFrom!).toLowerCase()}', style: sans(13, color: C.faint)),
                ]),
              ),
          ]),
      ],
      if (doneToday.isNotEmpty) ...[
        Padding(padding: const EdgeInsets.fromLTRB(4, 6, 4, 0), child: Text('Soltaste hoy (${doneToday.length})', style: label())),
        _Group(children: [
          for (final t in doneToday)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
              child: Row(children: [
                const Icon(Icons.check_rounded, size: 18, color: C.ok),
                const SizedBox(width: 12),
                Expanded(child: Text(t.title, style: sans(15, color: C.muted).copyWith(decoration: TextDecoration.lineThrough, decorationColor: C.faint))),
                Text(fmtDur(t.takenMs), style: nums(13, color: C.faint)),
              ]),
            ),
        ]),
      ],
    ];

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, _bottomPad),
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => children[i],
    );
  }
}

/// One matte panel holding a list, with hairlines between rows instead of a card per row.
class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});
  @override
  Widget build(BuildContext context) => Glass(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: C.line),
              children[i],
            ],
          ]),
        ),
      );
}

class HopeBanner extends StatelessWidget {
  final AppStore store;
  const HopeBanner({super.key, required this.store});
  @override
  Widget build(BuildContext context) {
    final p = store.star.progress;
    final left = rebirthNeed - p;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: C.violet.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: C.violet.withValues(alpha: .35)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Tu estrella explotó, pero de la nebulosa nace otra.', style: serif(19, height: 1.2)),
            const SizedBox(height: 4),
            Text('Termina $left ${left == 1 ? 'tarea más' : 'tareas más'} para encenderla.', style: sans(14, color: C.muted)),
          ]),
        ),
        const SizedBox(width: 12),
        for (var i = 0; i < rebirthNeed; i++)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: i < p ? null : Border.all(color: C.line2),
                gradient: i < p ? const RadialGradient(colors: [Colors.white, C.violet]) : null,
                boxShadow: i < p ? [BoxShadow(color: C.violet.withValues(alpha: .7), blurRadius: 12)] : null,
              ),
            ),
          ),
      ]),
    );
  }
}

class _BackupNudge extends StatelessWidget {
  final AppStore store;
  const _BackupNudge({required this.store});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(
          color: C.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: C.sky.withValues(alpha: .35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            store.lastBackup == null
                ? 'Aún no guardas un respaldo. Safari puede borrar los datos de una web que no abres seguido; guárdalo en Archivos o iCloud.'
                : 'Hace más de una semana de tu último respaldo (${fmtDay(store.lastBackup!)}).',
            style: sans(15, color: C.text, height: 1.4),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 8, children: [
            Pill('Guardar respaldo', small: true, color: C.sky, icon: Icons.ios_share_rounded, onTap: () => saveBackup(store)),
            Pill('Luego', small: true, onTap: store.snoozeBackup),
          ]),
        ]),
      );
}

class _Empty extends StatelessWidget {
  final String title, body;
  final Widget? action;
  const _Empty({required this.title, required this.body, this.action});
  @override
  Widget build(BuildContext context) => Glass(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: serif(26, height: 1.15)),
          const SizedBox(height: 10),
          Text(body, style: sans(16, color: C.muted, height: 1.45)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

/* ============================== task card ============================== */

class TaskCard extends StatefulWidget {
  final Task task;
  final AppStore store;
  final bool open;
  final VoidCallback onToggle, onEdit, onDelete;
  const TaskCard({super.key, required this.task, required this.store, required this.open, required this.onToggle, required this.onEdit, required this.onDelete});
  @override
  State<TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<TaskCard> with SingleTickerProviderStateMixin {
  late final AnimationController out = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  bool completing = false;
  Task get t => widget.task;
  AppStore get store => widget.store;

  @override
  void dispose() {
    out.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    if (completing) return;
    setState(() => completing = true);
    if (store.haptics) HapticFeedback.mediumImpact();
    await Future.delayed(const Duration(milliseconds: 260));
    await out.forward();
    store.complete(t.id);
  }

  @override
  Widget build(BuildContext context) {
    final cat = store.catOf(t);
    final running = t.runningSince != null;
    final sDone = t.subs.where((s) => s.done).length;
    final star = Theme.of(context).colorScheme.primary;
    final meta = sans(13.5, color: C.muted);

    final card = AnimatedBuilder(
      animation: out,
      builder: (_, child) {
        final v = Curves.easeInCubic.transform(out.value);
        return Opacity(opacity: 1 - v, child: Transform.translate(offset: Offset(0, -16 * v), child: child));
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        color: completing ? C.ok.withValues(alpha: .08) : Colors.transparent,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
            child: Row(children: [
              _CheckButton(done: completing, weight: t.size, onTap: _complete),
              const SizedBox(width: 6),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onToggle,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.title,
                          style: sans(17, w: FontWeight.w500, height: 1.25, color: completing ? C.muted : C.text)
                              .copyWith(decoration: completing ? TextDecoration.lineThrough : null, decorationColor: C.muted)),
                      const SizedBox(height: 4),
                      Wrap(spacing: 12, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        if (cat != null)
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Orb(color: Color(cat.color), size: 9),
                            const SizedBox(width: 5),
                            Text(cat.name, style: meta),
                          ]),
                        Text(sizeNames[t.size], style: meta),
                        if (t.due != null) _DueText(t),
                        if (t.subs.isNotEmpty) Text('$sDone de ${t.subs.length} pasos', style: meta),
                        if (t.repeat != Repeat.none) Text('↻ ${repeatNames[t.repeat]!.toLowerCase()}', style: meta),
                        if (running || t.activeMs > 0) Every(builder: (_) => Text(fmtClock(t.focusMs), style: nums(13.5, w: FontWeight.w500, color: running ? star : C.muted))),
                      ]),
                    ]),
                  ),
                ),
              ),
              _TimerButton(
                running: running,
                onTap: () {
                  if (store.haptics) HapticFeedback.lightImpact();
                  running ? store.pause(t.id) : store.start(t.id);
                },
              ),
            ]),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: widget.open ? _Detail(task: t, store: store, onEdit: widget.onEdit, onDelete: widget.onDelete) : const SizedBox(width: double.infinity),
          ),
        ]),
      ),
    );

    return Dismissible(
      key: ValueKey('d-${t.id}'),
      background: const _SwipeBg(left: true),
      secondaryBackground: const _SwipeBg(left: false),
      dismissThresholds: const {DismissDirection.startToEnd: .35, DismissDirection.endToStart: .35},
      onDismissed: (d) {
        if (d == DismissDirection.startToEnd) {
          store.complete(t.id);
        } else {
          widget.onDelete();
        }
      },
      child: card,
    );
  }
}

class _SwipeBg extends StatelessWidget {
  final bool left;
  const _SwipeBg({required this.left});
  @override
  Widget build(BuildContext context) {
    final c = left ? C.ok : C.hot;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      color: c.withValues(alpha: .16),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(left ? Icons.check_rounded : Icons.delete_outline_rounded, color: c),
        const SizedBox(width: 6),
        Text(left ? 'Hecha' : 'Borrar', style: sans(15, w: FontWeight.w700, color: c)),
      ]),
    );
  }
}

/// The circle you tap to finish a task. It's as big as the task weighs on you,
/// from a pebble (Chica) to a planet (Monstruo).
class _CheckButton extends StatelessWidget {
  final bool done;
  final int weight;
  final VoidCallback onTap;
  const _CheckButton({required this.done, required this.weight, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final d = 20.0 + 5.5 * (weight.clamp(1, 5) - 1);
    return Semantics(
      button: true,
      label: 'Marcar como hecha',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? C.ok : Colors.transparent,
                border: Border.all(color: done ? C.ok : C.text.withValues(alpha: .38), width: 1.5),
              ),
              child: AnimatedScale(
                scale: done ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
                child: Icon(Icons.check_rounded, color: C.ink, size: d * .62),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimerButton extends StatelessWidget {
  final bool running;
  final VoidCallback onTap;
  const _TimerButton({required this.running, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final star = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: running ? 'Pausar cronómetro' : 'Empezar cronómetro',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 44,
          height: 48,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: running ? star.withValues(alpha: .14) : Colors.transparent,
                border: Border.all(color: running ? star.withValues(alpha: .6) : C.line2),
              ),
              child: Icon(running ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 20, color: running ? star : C.muted),
            ),
          ),
        ),
      ),
    );
  }
}

/// When it's due, in the color of how close it is: orange today, red once it's overdue.
class _DueText extends StatelessWidget {
  final Task t;
  const _DueText(this.t);
  @override
  Widget build(BuildContext context) {
    final d = t.due! - nowMs();
    if (d < 0) return Text('Vencida, pesa el doble', style: sans(13.5, w: FontWeight.w500, color: C.hot));
    final text = d < 3600000
        ? 'Vence en ${(d / 60000).ceil()} min'
        : dayKey(t.due!) == dayKey(nowMs())
            ? 'Hoy a las ${fmtTime(t.due!)}'
            : 'Vence ${fmtDate(t.due!)}';
    return Text(text, style: sans(13.5, w: d < 86400000 ? FontWeight.w500 : FontWeight.w400, color: d < 86400000 ? C.warn : C.muted));
  }
}

class _Detail extends StatefulWidget {
  final Task task;
  final AppStore store;
  final VoidCallback onEdit, onDelete;
  const _Detail({required this.task, required this.store, required this.onEdit, required this.onDelete});
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  late final notes = TextEditingController(text: widget.task.notes);
  final sub = TextEditingController();
  final subFocus = FocusNode();
  Timer? _debounce;
  Task get t => widget.task;
  AppStore get store => widget.store;

  @override
  void dispose() {
    _debounce?.cancel();
    store.setNotes(t.id, notes.text);
    notes.dispose();
    sub.dispose();
    subFocus.dispose();
    super.dispose();
  }

  static const _ev = {'created': 'Creada', 'started': 'Empezaste', 'paused': 'Pausaste', 'done': 'Completada', 'reopened': 'Reabierta', 'edited': 'Editada', 'sub': 'Paso hecho'};
  static const _evColor = {'done': C.ok, 'started': C.sky, 'paused': C.warn, 'reopened': C.hot, 'sub': C.violet, 'edited': Color(0xFFFFD58A)};

  @override
  Widget build(BuildContext context) {
    final running = t.runningSince != null;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .025), border: const Border(top: BorderSide(color: C.line))),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: _Kv('Tiempo enfocado', running || t.activeMs > 0 ? null : '—', live: running || t.activeMs > 0 ? t : null)),
          const SizedBox(width: 8),
          Expanded(child: _Kv('Desde que la anotaste', fmtDur(nowMs() - t.createdAt))),
        ]),
        if (t.due != null) ...[
          const SizedBox(height: 8),
          _Kv('Fecha límite', fmtWhen(t.due!)),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            Pill('Agregar a Calendario', small: true, color: C.sky, icon: Icons.event_rounded, onTap: () => Reminders.instance.addToCalendar(t)),
            if (t.remind) Padding(padding: const EdgeInsets.only(top: 8), child: Text(kIsWeb ? 'Agrégala al Calendario y el iPhone te avisa 1 día, 3 h, 1 h y 30 min antes.' : 'Te aviso 1 día, 3 h, 1 h y 30 min antes.', style: sans(13, color: C.faint, height: 1.35))),
          ]),
        ],
        const SizedBox(height: 16),
        Text('Pasos', style: label()),
        const SizedBox(height: 8),
        for (final s in t.subs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              GestureDetector(
                onTap: () {
                  if (store.haptics) HapticFeedback.lightImpact();
                  store.toggleSub(t.id, s.id);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: s.done ? C.ok : Colors.transparent,
                    border: Border.all(color: s.done ? C.ok : C.line2, width: 1.5),
                  ),
                  child: s.done ? const Icon(Icons.check_rounded, size: 16, color: C.ink) : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(s.text,
                    style: sans(15, color: s.done ? C.faint : C.text).copyWith(decoration: s.done ? TextDecoration.lineThrough : null, decorationColor: C.faint)),
              ),
              GestureDetector(onTap: () => store.removeSub(t.id, s.id), child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.close_rounded, size: 18, color: C.faint))),
            ]),
          ),
        Row(children: [
          Expanded(
            child: _Field(
              controller: sub,
              focus: subFocus,
              hint: 'Agregar un paso',
              onSubmit: (v) {
                if (v.trim().isEmpty) return;
                store.addSub(t.id, v.trim());
                sub.clear();
                subFocus.requestFocus();
              },
            ),
          ),
          const SizedBox(width: 8),
          Pill('Agregar', small: true, onTap: () {
            if (sub.text.trim().isEmpty) return;
            store.addSub(t.id, sub.text.trim());
            sub.clear();
          }),
        ]),
        if (t.subs.isEmpty) ...[
          const SizedBox(height: 8),
          Text('Partir algo grande en pasos chicos baja la carga poco a poco.', style: sans(13.5, color: C.faint)),
        ],
        const SizedBox(height: 16),
        Text('Notas', style: label()),
        const SizedBox(height: 8),
        _Field(
          controller: notes,
          hint: 'Números, links, lo que necesites recordar',
          lines: 3,
          onChanged: (v) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 600), () => store.setNotes(t.id, v));
          },
        ),
        const SizedBox(height: 16),
        Text('Traza', style: label()),
        const SizedBox(height: 8),
        for (var i = 0; i < t.log.length; i++)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: 14,
                child: Column(children: [
                  const SizedBox(height: 9),
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _evColor[t.log[i].e] ?? C.faint),
                  ),
                  if (i < t.log.length - 1) Expanded(child: Container(width: 1, color: C.line2)),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text('${_ev[t.log[i].e] ?? t.log[i].e}${t.log[i].x != null ? ': ${t.log[i].x}' : ''}', style: sans(14)),
                ),
              ),
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(fmtWhen(t.log[i].t), style: nums(12.5, color: C.faint))),
            ]),
          ),
        const SizedBox(height: 16),
        Wrap(spacing: 10, children: [
          Pill('Editar', small: true, onTap: widget.onEdit),
          Pill('Borrar', small: true, color: C.hot, onTap: widget.onDelete),
        ]),
      ]),
    );
  }
}

class _Kv extends StatelessWidget {
  final String k;
  final String? v;
  final Task? live;
  const _Kv(this.k, this.v, {this.live});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: sans(12.5, color: C.muted)),
          const SizedBox(height: 2),
          live != null ? Every(builder: (_) => Text(fmtClock(live!.focusMs), style: nums(17, w: FontWeight.w500))) : Text(v ?? '', style: nums(17, w: FontWeight.w500)),
        ]),
      );
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final int lines;
  final FocusNode? focus;
  final ValueChanged<String>? onSubmit, onChanged;
  const _Field({super.key, required this.controller, required this.hint, this.lines = 1, this.focus, this.onSubmit, this.onChanged});
  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        focusNode: focus,
        minLines: lines,
        maxLines: lines == 1 ? 1 : 6,
        onSubmitted: onSubmit,
        onChanged: onChanged,
        textInputAction: lines == 1 ? TextInputAction.done : TextInputAction.newline,
        style: sans(16),
        cursorColor: Theme.of(context).colorScheme.primary,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: sans(16, color: C.faint),
          filled: true,
          fillColor: Colors.white.withValues(alpha: .05),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.line)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5)),
        ),
      );
}

/// Exposed for the sheet.
class GlassField extends _Field {
  const GlassField({super.key, required super.controller, required super.hint, super.lines, super.focus, super.onSubmit, super.onChanged});
}
