import 'dart:math';

import 'package:flutter/material.dart';

import '../models.dart';
import '../star/solar_system.dart';
import '../store.dart';
import 'pages_goals.dart' show fire;
import 'pages_tasks.dart';
import 'star_explorer.dart';
import 'theme.dart';

const _bottomPad = 170.0;
const _kindName = {PlanetKind.rocky: 'Rocoso', PlanetKind.gas: 'Gigante gaseoso', PlanetKind.ice: 'Helado'};

class StarPage extends StatelessWidget {
  final AppStore store;
  final ValueNotifier<(String, bool)?> stamp;
  const StarPage({super.key, required this.store, required this.stamp});

  @override
  Widget build(BuildContext context) {
    final load = store.load;
    final nebula = store.star.phase == Phase.nebula;
    final cur = store.level;
    final color = Color(cur.color);
    final solar = SolarScene.of(store);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, _bottomPad),
      children: [
        GestureDetector(
          onTap: () => openStarExplorer(context, store),
          child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), color: const Color(0x66020308)),
            foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(28), border: Border.all(color: C.line)),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              Positioned.fill(child: SolarSystem(store: store)),
              Positioned(
                left: 18,
                bottom: 16,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nebula ? 'Nebulosa' : cur.name, style: serif(40, color: color, height: 1.05)),
                  Text(nebula ? 'Nace una estrella: ${store.star.progress} de $rebirthNeed' : '${(load * 100).round()}% de carga', style: nums(14, color: C.muted)),
                ]),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: ValueListenableBuilder<(String, bool)?>(
                    valueListenable: stamp,
                    builder: (_, v, _) => AnimatedSwitcher(
                      duration: const Duration(milliseconds: 500),
                      transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: FadeTransition(opacity: a, child: c)),
                      child: v == null
                          ? const SizedBox.shrink()
                          : Center(
                              key: ValueKey(v.$1),
                              child: Glass(
                                blur: true,
                                radius: 99,
                                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
                                child: Text(v.$1, style: serif(34, color: v.$2 ? const Color(0xFFD6F0FF) : const Color(0xFFFFD0E8))),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 14,
                bottom: 16,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
                  decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line2)),
                  child: Row(children: [
                    const Icon(Icons.zoom_out_map_rounded, size: 16, color: C.text),
                    const SizedBox(width: 6),
                    Text('Explorar', style: sans(14, w: FontWeight.w500)),
                  ]),
                ),
              ),
            ]),
          ),
          ),
        ),
        const SizedBox(height: 14),
        if (nebula) ...[HopeBanner(store: store), const SizedBox(height: 14)],
        Text('Mi estrella', style: pageTitle()),
        const SizedBox(height: 6),
        Text('Cada tarea pendiente le suma carga. Las vencidas pesan el doble. Si pasa de 100% explota, y de la nebulosa nace una nueva en cuanto terminas $rebirthNeed tareas.',
            style: sans(15, color: C.muted, height: 1.45)),
        const SizedBox(height: 14),
        Glass(
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            for (var i = 0; i < starLevels.length; i++) _Rung(level: starLevels[i], lo: i == 0 ? 0 : starLevels[i - 1].max, now: starLevels[i] == cur, last: i == starLevels.length - 1),
          ]),
        ),
        const SizedBox(height: 14),
        Glass(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Tu sistema solar', style: label()),
            const SizedBox(height: 12),
            if (solar.planets.isEmpty)
              Text('Crea tipos de tareas y aparecerán como planetas girando alrededor de tu estrella.', style: sans(13, color: C.faint))
            else
              for (final p in solar.planets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Orb(color: p.color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.name, style: sans(16, w: FontWeight.w500)),
                        Text(
                          '${_kindName[p.kind]}${p.ring ? ' con anillos' : ''}, ${p.moons == 0 ? 'sin lunas' : p.moons == 1 ? '1 luna' : '${p.moons} lunas'}. ${dueLabel(p.nextDue)}',
                          style: sans(13, color: p.urgency > .6 ? C.warn : C.muted),
                        ),
                      ]),
                    ),
                    Text('${store.pctOf(p.load)}%', style: nums(14, color: C.muted)),
                  ]),
                ),
            const SizedBox(height: 4),
            Text(
              'Cada tipo de tarea es un planeta: crece con su carga y su órbita se acerca a la estrella cuando se acerca la fecha límite. '
              'Cada subtarea pendiente es una luna. Cada tarea que terminas queda como una roca en el cinturón de asteroides '
              '(${solar.belt.length}${solar.belt.length >= maxRocks ? '+' : ''}). Si la estrella explota, los planetas salen disparados.',
              style: sans(13.5, color: C.faint, height: 1.45),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        _Facts([
          ('Carga ahora', '${(load * 100).round()}%', color),
          ('Supernovas', '${store.star.supernovas}', C.violet),
          ('Renacimientos', '${store.star.rebirths}', C.ok),
        ]),
      ],
    );
  }
}

class _Rung extends StatelessWidget {
  final StarLevel level;
  final double lo;
  final bool now, last;
  const _Rung({required this.level, required this.lo, required this.now, required this.last});
  @override
  Widget build(BuildContext context) {
    final color = Color(level.color);
    final range = last ? '> 100%' : '${(lo * 100).round()}–${(level.max * 100).round()}%';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: now ? color.withValues(alpha: .08) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: now ? color.withValues(alpha: .4) : Colors.transparent),
      ),
      child: Row(children: [
        StarDot(color: color, size: now ? 18 : 12),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(level.name, style: serif(20, color: now ? color : C.text, height: 1.15)),
            const SizedBox(height: 2),
            Text(level.hint, style: sans(14, color: C.muted, height: 1.3)),
          ]),
        ),
        const SizedBox(width: 8),
        Text(now ? 'Ahora' : range, style: nums(13, w: now ? FontWeight.w700 : FontWeight.w400, color: now ? color : C.faint)),
      ]),
    );
  }
}

/// A few figures read as a short table: what it is on the left, the number on the right.
class _Facts extends StatelessWidget {
  final List<(String, String, Color)> items;
  const _Facts(this.items);
  @override
  Widget build(BuildContext context) => Glass(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, color: C.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text(items[i].$1, style: sans(16, color: C.muted))),
                Text(items[i].$2, style: nums(22, w: FontWeight.w500, color: items[i].$3)),
              ]),
            ),
          ],
        ]),
      );
}

/* ============================== progress ============================== */

class StatsPage extends StatelessWidget {
  final AppStore store;
  final VoidCallback onGoTasks;
  const StatsPage({super.key, required this.store, required this.onGoTasks});

  @override
  Widget build(BuildContext context) {
    final done = store.done;
    if (done.isEmpty) {
      return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, _bottomPad), children: [
        Text('Tu progreso', style: pageTitle()),
        const SizedBox(height: 14),
        Glass(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Aquí verás todo lo que soltaste.', style: serif(26, height: 1.15)),
            const SizedBox(height: 10),
            Text('Cuánta carga le quitaste a tu estrella, cuánto tardaste en cada cosa, tu racha de días y la historia completa. Completa tu primera tarea para empezar.',
                style: sans(16, color: C.muted, height: 1.45)),
            const SizedBox(height: 16),
            Pill('Ir a mis tareas', primary: true, onTap: onGoTasks),
          ]),
        ),
      ]);
    }
    final freed = store.pctOf(done.fold<double>(0, (a, t) => a + t.size));
    final days = List.generate(7, (i) => DateTime.now().subtract(Duration(days: 6 - i)));
    final perDay = days.map((d) => done.where((t) => dayKey(t.completedAt!) == dayKey(d.millisecondsSinceEpoch)).length).toList();
    final maxDay = max(1, perDay.reduce(max));
    final times = done.map((t) => t.takenMs).toList();
    final avg = times.reduce((a, b) => a + b) ~/ times.length;
    final fastest = done.reduce((a, b) => b.takenMs < a.takenMs ? b : a);
    final biggest = done.reduce((a, b) => b.size > a.size ? b : a);
    const wd = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

    final catRows = <Widget>[];
    for (final (id, name, color) in [...store.sortedCats.map((c) => (c.id, c.name, Color(c.color))), (null, 'Sin tipo', Colors.white)]) {
      final ts = store.tasks.values.where((t) => (id == null ? store.catOf(t) == null : t.catId == id) && (t.completedAt != null || t.isVisible)).toList();
      if (ts.isEmpty) continue;
      final d = ts.where((t) => t.completedAt != null).length;
      catRows.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(name, style: sans(16))), Text('$d de ${ts.length}', style: nums(14, color: C.muted))]),
          const SizedBox(height: 6),
          _Bar(frac: d / ts.length, color: color),
        ]),
      ));
    }

    final hist = <Widget>[];
    var rows = <Widget>[];
    String last = '';
    void flush() {
      if (rows.isEmpty) return;
      hist.add(Glass(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: C.line),
            rows[i],
          ],
        ]),
      ));
      rows = [];
    }

    for (final t in done.take(80)) {
      final k = dayKey(t.completedAt!);
      if (k != last) {
        flush();
        hist.add(Padding(padding: const EdgeInsets.fromLTRB(4, 14, 0, 8), child: Text(fmtDay(t.completedAt!), style: label())));
        last = k;
      }
      final cat = store.catOf(t);
      final onTime = t.due == null ? '' : (t.completedAt! <= t.due! ? ', a tiempo' : ', después del límite');
      rows.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Orb(color: cat != null ? Color(cat.color) : C.muted, size: 9),
            const SizedBox(width: 10),
            Expanded(child: Text(t.title, style: sans(16, w: FontWeight.w500))),
            const SizedBox(width: 8),
            Text(fmtDur(t.takenMs), style: nums(14, color: C.ok)),
          ]),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.only(left: 19),
            child: Text(
              '${cat?.name ?? 'Sin tipo'}, ${sizeNames[t.size].toLowerCase()}${t.subs.isNotEmpty ? ', ${t.subs.length} pasos' : ''}. '
              'Anotada ${fmtWhen(t.createdAt)}, hecha ${fmtWhen(t.completedAt!)}$onTime.',
              style: sans(13, color: C.faint, height: 1.35),
            ),
          ),
        ]),
      ));
    }
    flush();

    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, _bottomPad), children: [
      Text('Tu progreso', style: pageTitle()),
      const SizedBox(height: 14),
      _Facts([
        ('Tareas hechas', '${done.length}', C.ok),
        ('Carga que soltaste', '$freed%', Theme.of(context).colorScheme.primary),
        (store.streak == 1 ? 'Día de racha' : 'Días de racha', '${store.streak}', fire),
      ]),
      const SizedBox(height: 14),
      Glass(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tareas por día, esta semana', style: label()),
          const SizedBox(height: 14),
          SizedBox(
            height: 150,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Text(perDay[i] > 0 ? '${perDay[i]}' : '', style: nums(13, w: FontWeight.w500, color: i == 6 ? C.text : C.muted)),
                    const SizedBox(height: 6),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: perDay[i] / maxDay),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Container(
                        width: 24,
                        height: max(3, 100 * v),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          color: i == 6 ? Theme.of(context).colorScheme.primary : C.text.withValues(alpha: perDay[i] > 0 ? .32 : .1),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(i == 6 ? 'Hoy' : wd[days[i].weekday - 1], style: sans(13, w: i == 6 ? FontWeight.w700 : FontWeight.w400, color: i == 6 ? C.text : C.faint)),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Glass(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tiempos', style: label()),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Mini('Promedio', fmtDur(avg))),
            const SizedBox(width: 8),
            Expanded(child: _Mini('Más rápida', fmtDur(fastest.takenMs))),
          ]),
          const SizedBox(height: 8),
          _Mini('Lo más grande que soltaste', '${biggest.title} (${sizeNames[biggest.size].toLowerCase()})'),
        ]),
      ),
      if (catRows.isNotEmpty) ...[
        const SizedBox(height: 14),
        Glass(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Avance por tipo', style: label()), const SizedBox(height: 12), ...catRows])),
      ],
      const SizedBox(height: 18),
      Text('Historial', style: pageTitle().copyWith(fontSize: 26)),
      ...hist,
    ]);
  }
}

class _Mini extends StatelessWidget {
  final String k, v;
  const _Mini(this.k, this.v);
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: sans(13, color: C.muted)),
          const SizedBox(height: 2),
          Text(v, style: nums(16, w: FontWeight.w500)),
        ]),
      );
}

class _Bar extends StatelessWidget {
  final double frac;
  final Color color;
  const _Bar({required this.frac, required this.color});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: Stack(children: [
          Container(height: 8, color: Colors.white.withValues(alpha: .08)),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: frac),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => FractionallySizedBox(
              widthFactor: v,
              child: Container(height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99))),
            ),
          ),
        ]),
      );
}
